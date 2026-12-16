#include <Adafruit_GFX.h>
#include <Adafruit_ST7735.h>
#include <HardwareSerial.h>

#define TFT_CS    22 //CS
#define TFT_DC    21 //A0
#define TFT_RST   19 //RST
Adafruit_ST7735 tft = Adafruit_ST7735(TFT_CS, TFT_DC, TFT_RST);

#define RXD2 16
#define TXD2 17

// Grid (10x20)
#define GRID_WIDTH   10
#define GRID_HEIGHT  20
#define BLOCK_SIZE   8

// Helper
static inline uint16_t rgb565(uint8_t r, uint8_t g, uint8_t b) {
  return ((r & 0xF8) << 8) | ((g & 0xFC) << 3) | (b >> 3);
}

// Dim RGB565 color
static inline uint16_t dimColor(uint16_t c, uint8_t frac) {
  uint8_t r5 = (c >> 11) & 0x1F;
  uint8_t g6 = (c >> 5)  & 0x3F;
  uint8_t b5 = (c >> 0)  & 0x1F;
  r5 = (uint8_t)((r5 * (uint16_t)frac) / 255);
  g6 = (uint8_t)((g6 * (uint16_t)frac) / 255);
  b5 = (uint8_t)((b5 * (uint16_t)frac) / 255);
  return (uint16_t)((r5 << 11) | (g6 << 5) | b5);
}

const uint16_t GRID_LINE_COLOR = rgb565(24, 24, 24);
const uint16_t BLOCK_OUTLINE_COLOR = ST77XX_BLACK;

const uint16_t BORDER_COLOR = rgb565(90, 90, 90);
const int BORDER_THICK = 2;

byte gameGrid[GRID_HEIGHT][GRID_WIDTH]; 
byte prevGrid[GRID_HEIGHT][GRID_WIDTH];  
byte stagingGrid[GRID_HEIGHT][GRID_WIDTH];

const uint16_t blockColors[] = {
  ST77XX_BLACK,   // 0 empty
  ST77XX_CYAN,    // 1
  ST77XX_YELLOW,  // 2
  ST77XX_MAGENTA, // 3
  ST77XX_GREEN,   // 4
  ST77XX_RED,     // 5
  ST77XX_BLUE,    // 6
  ST77XX_ORANGE   // 7
};

// Receive FSM
enum RecvState { WAIT_FOR_START_BYTE, READING_HEADER, READING_FRAME };
RecvState currentState = WAIT_FOR_START_BYTE;
int bytesRead = 0;
const byte START_BYTE = 0xFF;
const byte HEADER_MASK = 0xF8;
const byte HEADER_TAG  = 0xA0;

byte lastHeaderByte = 0;
byte currentShapeCode = 0; // 0..7 
const char* shapeNames[8] = {"EMPTY","I","O","S","Z","L","J","T"};

// Debug flags
bool debugPrintBytes = false;
bool debugPrintFrame = true;
bool debugPrintGridASCII = true;
bool debugPrintHeader = false;
bool dbgFPS = false;  // show FPS
bool dbgFIL = false;  // show filled cells
bool dbgFRM = false;  // show frames drawn
bool dbgSH  = false;  // show current shape

// Timing
unsigned long lastByteMillis = 0;
const unsigned long frameTimeoutMs = 50;
volatile bool frameReady = false;      

int tftW = 128, tftH = 160;
int panelX = GRID_WIDTH * BLOCK_SIZE; // 80
int panelW = 0;

unsigned long fpsWindowStart = 0;
uint32_t fpsFramesAccum = 0;
float fpsValue = 0.0f;
uint32_t framesDrawn = 0;

// Ghost piece
struct Cell { int r; int c; };
Cell prevGhost[4];
bool prevGhostValid = false;
bool showGhost = true;

void setAllDebug(bool on) { dbgFPS = dbgFIL = dbgFRM = dbgSH = on; }
void clearPanelLine(int y, int h = 12) { tft.fillRect(panelX, y - 1, panelW, h, ST77XX_BLACK); }

void drawGridBackground();
void drawGridUBorder();
void drawBlockWithOutline(int r, int c, uint16_t fillColor);
void drawEmptyCell(int r, int c);
void updateGameGridIncremental();
void onFrameDrawn();
void drawSidePanelInit();
void updateSidePanel(bool force);
int countFilledCells();
void printGridASCII(); 

void erasePreviousGhost();
void redrawCell(int r, int c);
bool findActivePieceCluster(Cell outCells[4]);
void drawGhostOverlay();

void setup() {
  Serial.begin(115200);
  while (!Serial) { delay(10); }
  Serial.println("ESP32 UART Receiver - header+grid with ghost preview and toggleable debug panel");
  Serial.println("Debug UI toggles on USB Serial:");
  Serial.println("  d = toggle all debug lines");
  Serial.println("  1 = toggle FPS, 2 = toggle FIL, 3 = toggle FRM, 4 = toggle SH");
  Serial.println("  g = toggle Ghost overlay");

  tft.initR(INITR_BLACKTAB);
  tft.setRotation(2);
  tftW = tft.width();
  tftH = tft.height();
  panelX = GRID_WIDTH * BLOCK_SIZE; 
  panelW = tftW - panelX;          

  tft.fillScreen(ST77XX_BLACK);
  drawGridBackground();   // includes grid + U border

  drawSidePanelInit();

  for (int r = 0; r < GRID_HEIGHT; r++) {
    for (int c = 0; c < GRID_WIDTH; c++) {
      gameGrid[r][c] = 0;
      prevGrid[r][c] = 0xFF;  // force initial draw
      stagingGrid[r][c] = 0;
    }
  }

  Serial2.setRxBufferSize(2048);
  Serial2.begin(115200, SERIAL_8N1, RXD2, TXD2);
  Serial.println("UART ready.");

  fpsWindowStart = millis();
}

void loop() {
  while (Serial.available() > 0) {
    char ch = (char)Serial.read();
    if (ch == 'd' || ch == 'D') {
      bool allOn = !(dbgFPS || dbgFIL || dbgFRM || dbgSH);
      setAllDebug(allOn);
      Serial.print("Debug panel all -> "); Serial.println(allOn ? "ON" : "OFF");
      updateSidePanel(true);
    } else if (ch == '1') {
      dbgFPS = !dbgFPS; Serial.print("dbgFPS -> "); Serial.println(dbgFPS);
      updateSidePanel(true);
    } else if (ch == '2') {
      dbgFIL = !dbgFIL; Serial.print("dbgFIL -> "); Serial.println(dbgFIL);
      updateSidePanel(true);
    } else if (ch == '3') {
      dbgFRM = !dbgFRM; Serial.print("dbgFRM -> "); Serial.println(dbgFRM);
      updateSidePanel(true);
    } else if (ch == '4') {
      dbgSH  = !dbgSH;  Serial.print("dbgSH  -> "); Serial.println(dbgSH);
      updateSidePanel(true);
    } else if (ch == 'g' || ch == 'G') {
      showGhost = !showGhost; Serial.print("Ghost -> "); Serial.println(showGhost ? "ON" : "OFF");
    }
  }

  while (Serial2.available() > 0) {
    byte incoming = Serial2.read();
    lastByteMillis = millis();

    if (debugPrintBytes) {
      Serial.print("RX ");
      if (incoming < 0x10) Serial.print('0');
      Serial.println(incoming, HEX);
    }

    switch (currentState) {
      case WAIT_FOR_START_BYTE:
        if (incoming == START_BYTE) {
          currentState = READING_HEADER;
          bytesRead = 0;
        }
        break;

      case READING_HEADER:
        if (incoming == START_BYTE) {
          // 0xFF (noise or back-to-back starts)
          break;
        }
        lastHeaderByte = incoming;
        if ((lastHeaderByte & HEADER_MASK) != HEADER_TAG) {
          if (debugPrintHeader) {
            Serial.print("Invalid header 0x");
            if (lastHeaderByte < 0x10) Serial.print('0');
            Serial.println(lastHeaderByte, HEX);
          }
          currentState = WAIT_FOR_START_BYTE;
          bytesRead = 0;
          break;
        }
        currentShapeCode = (lastHeaderByte & 0x07); // low 3 bits
        if (debugPrintHeader) {
          Serial.print("Header OK: shape=");
          Serial.print(currentShapeCode);
          Serial.print(" (");
          Serial.print(shapeNames[(currentShapeCode <= 7) ? currentShapeCode : 0]);
          Serial.println(")");
        }
        currentState = READING_FRAME;
        bytesRead = 0;
        break;

      case READING_FRAME: {
        if (incoming == START_BYTE) {
          currentState = READING_HEADER;
          bytesRead = 0;
          break;
        }

        int row = bytesRead / GRID_WIDTH;
        int col = bytesRead % GRID_WIDTH;

        if (row >= 0 && row < GRID_HEIGHT && col >= 0 && col < GRID_WIDTH) {
          stagingGrid[row][col] = incoming;
        }
        bytesRead++;

        if (bytesRead >= (GRID_WIDTH * GRID_HEIGHT)) {
          for (int r = 0; r < GRID_HEIGHT; r++) {
            for (int c = 0; c < GRID_WIDTH; c++) {
              gameGrid[r][c] = stagingGrid[r][c];
            }
          }
          frameReady = true;

          if (debugPrintFrame) {
            Serial.println("=== FULL FRAME RECEIVED ===");
          }
          if (debugPrintGridASCII) {
            printGridASCII();
          }

          currentState = WAIT_FOR_START_BYTE;
          bytesRead = 0;
        }
      } break;
    } 
  }

  // drop partial frames
  if ((currentState == READING_FRAME || currentState == READING_HEADER) &&
      (millis() - lastByteMillis) > frameTimeoutMs) {
    currentState = WAIT_FOR_START_BYTE;
    bytesRead = 0;
  }

  if (frameReady) {
    erasePreviousGhost();
    updateGameGridIncremental();
    if (showGhost) {
      drawGhostOverlay();
    }
    drawGridUBorder();
    onFrameDrawn(); // update panel and FPS
    frameReady = false;
  }
  updateSidePanel(false);
}

void drawGridBackground() {
  const int gridW = GRID_WIDTH * BLOCK_SIZE;
  const int gridH = GRID_HEIGHT * BLOCK_SIZE;

  tft.fillRect(0, 0, gridW, gridH, ST77XX_BLACK);
  for (int x = 0; x <= GRID_WIDTH; x++) {
    int xpix = x * BLOCK_SIZE;
    tft.drawFastVLine(xpix, 0, gridH, GRID_LINE_COLOR);
  }
  for (int y = 0; y <= GRID_HEIGHT; y++) {
    int ypix = y * BLOCK_SIZE;
    // avoid drawing at y==gridH
    if (ypix < gridH) tft.drawFastHLine(0, ypix, gridW, GRID_LINE_COLOR);
  }
  drawGridUBorder();
}

void drawGridUBorder() {
  const int gridW = GRID_WIDTH * BLOCK_SIZE;  // 80
  const int gridH = GRID_HEIGHT * BLOCK_SIZE; // 160
  // left vertical
  tft.fillRect(0, 0, BORDER_THICK, gridH, BORDER_COLOR);
  // right vertical
  tft.fillRect(gridW - BORDER_THICK, 0, BORDER_THICK, gridH, BORDER_COLOR);
  // bottom
  tft.fillRect(0, gridH - BORDER_THICK, gridW, BORDER_THICK, BORDER_COLOR);
}

void drawBlockWithOutline(int r, int c, uint16_t fillColor) {
  int x = c * BLOCK_SIZE;
  int y = r * BLOCK_SIZE;

  if (BLOCK_SIZE > 2) {
    tft.fillRect(x + 1, y + 1, BLOCK_SIZE - 2, BLOCK_SIZE - 2, fillColor);
  } else {
    tft.fillRect(x, y, BLOCK_SIZE, BLOCK_SIZE, fillColor);
  }
  tft.drawRect(x, y, BLOCK_SIZE, BLOCK_SIZE, BLOCK_OUTLINE_COLOR);
}

void drawEmptyCell(int r, int c) {
  int x = c * BLOCK_SIZE;
  int y = r * BLOCK_SIZE;

  tft.fillRect(x, y, BLOCK_SIZE, BLOCK_SIZE, ST77XX_BLACK);
  tft.drawFastVLine(x, y, BLOCK_SIZE, GRID_LINE_COLOR);
  tft.drawFastHLine(x, y, BLOCK_SIZE, GRID_LINE_COLOR);
  if (c == GRID_WIDTH - 1) tft.drawFastVLine(x + BLOCK_SIZE, y, BLOCK_SIZE, GRID_LINE_COLOR);
  // drawing out of bounds
  if (r == GRID_HEIGHT - 1) {
  } else {
    tft.drawFastHLine(x, y + BLOCK_SIZE, BLOCK_SIZE, GRID_LINE_COLOR);
  }
}

void updateGameGridIncremental() {
  for (int r = 0; r < GRID_HEIGHT; r++) {
    for (int c = 0; c < GRID_WIDTH; c++) {
      byte now = gameGrid[r][c];
      byte was = prevGrid[r][c];
      if (now == was) continue;

      uint8_t idx = now;
      if (idx >= (sizeof(blockColors) / sizeof(blockColors[0]))) idx = 0;
      uint16_t color = blockColors[idx];

      if (now == 0) {
        drawEmptyCell(r, c);
      } else {
        drawBlockWithOutline(r, c, color);
      }
      prevGrid[r][c] = now;
    }
  }
}

void drawSidePanelInit() {
  // panel background
  panelW = tftW - panelX;
  tft.fillRect(panelX, 0, panelW, tftH, ST77XX_BLACK);
  // separator
  tft.drawFastVLine(panelX - 1, 0, tftH, rgb565(40, 40, 40));

  tft.setTextWrap(false);
  tft.setTextSize(1);
  tft.setTextColor(ST77XX_WHITE);

  tft.setCursor(panelX + 4, 6);
  tft.print("TETRIS");
  tft.setCursor(panelX + 4, 16);
  tft.print("DUEL");
  tft.setCursor(panelX + 4, 26);
  tft.print("V1.0");
}

const int Y_FPS = 34;
const int Y_FIL = 46;
const int Y_FRM = 58;
const int Y_SH  = 70;

void updateSidePanel(bool force) {
  static unsigned long lastUiUpdate = 0;
  unsigned long now = millis();
  if (!force && (now - lastUiUpdate) < 200) return;
  lastUiUpdate = now;

  tft.setTextSize(1);
  tft.setTextColor(ST77XX_WHITE, ST77XX_BLACK);

  clearPanelLine(Y_FPS);
  if (dbgFPS) {
    tft.setCursor(panelX + 4, Y_FPS);
    tft.print("FPS:");
    tft.setCursor(panelX + 34, Y_FPS);
    char buf[16];
    snprintf(buf, sizeof(buf), "%4.1f  ", fpsValue);
    tft.print(buf);
  }

  clearPanelLine(Y_FIL);
  if (dbgFIL) {
    tft.setCursor(panelX + 4, Y_FIL);
    tft.print("FIL:");
    int filled = countFilledCells();
    tft.setCursor(panelX + 44, Y_FIL);
    char buf[16];
    snprintf(buf, sizeof(buf), "%3d  ", filled);
    tft.print(buf);
  }

  clearPanelLine(Y_FRM);
  if (dbgFRM) {
    tft.setCursor(panelX + 4, Y_FRM);
    tft.print("FRM:");
    tft.setCursor(panelX + 52, Y_FRM);
    char buf[16];
    snprintf(buf, sizeof(buf), "%lu   ", (unsigned long)framesDrawn);
    tft.print(buf);
  }

  clearPanelLine(Y_SH);
  if (dbgSH) {
    tft.setCursor(panelX + 4, Y_SH);
    tft.print("SH:");
    tft.setCursor(panelX + 24, Y_SH);
    const char* name = shapeNames[(currentShapeCode <= 7) ? currentShapeCode : 0];
    char buf[20];
    snprintf(buf, sizeof(buf), "%s(%u)   ", name, currentShapeCode);
    tft.print(buf);
  }
}

int countFilledCells() {
  int cnt = 0;
  for (int r = 0; r < GRID_HEIGHT; r++) {
    for (int c = 0; c < GRID_WIDTH; c++) {
      if (gameGrid[r][c] != 0) cnt++;
    }
  }
  return cnt;
}

void onFrameDrawn() {
  framesDrawn++;
  fpsFramesAccum++;
  updateSidePanel(false);
}

void printGridASCII() {
  Serial.print("Header: 0x");
  if (lastHeaderByte < 0x10) Serial.print('0');
  Serial.print(lastHeaderByte, HEX);
  Serial.print("  shape=");
  Serial.print(currentShapeCode);
  Serial.print(" (");
  Serial.print(shapeNames[(currentShapeCode <= 7) ? currentShapeCode : 0]);
  Serial.println(")");
  Serial.println("Grid ASCII (top row = row 0):");
  for (int r = 0; r < GRID_HEIGHT; r++) {
    for (int c = 0; c < GRID_WIDTH; c++) {
      byte v = gameGrid[r][c];
      char ch = (v == 0) ? '.' : '#';
      Serial.print(ch);
    }
    Serial.print("   ");
    for (int c = 0; c < GRID_WIDTH; c++) {
      byte v = gameGrid[r][c];
      if (v < 10) Serial.print('0');
      Serial.print(v);
      Serial.print(' ');
    }
    Serial.println();
  }
  Serial.println("============================");
}

void drawGhostOverlay() {
  if (currentShapeCode == 0) {
    prevGhostValid = false;
    return;
  }

  Cell active[4];
  if (!findActivePieceCluster(active)) {
    prevGhostValid = false;
    return;
  }

  bool occ[GRID_HEIGHT][GRID_WIDTH];
  for (int r = 0; r < GRID_HEIGHT; r++)
    for (int c = 0; c < GRID_WIDTH; c++)
      occ[r][c] = (gameGrid[r][c] != 0);
  for (int i = 0; i < 4; i++) occ[active[i].r][active[i].c] = false;

  Cell dropCells[4];
  for (int i = 0; i < 4; i++) dropCells[i] = active[i];

  bool canDrop = true;
  while (canDrop) {
    for (int i = 0; i < 4; i++) {
      int nr = dropCells[i].r + 1;
      int nc = dropCells[i].c;
      if (nr >= GRID_HEIGHT || occ[nr][nc]) { canDrop = false; break; }
    }
    if (canDrop) for (int i = 0; i < 4; i++) dropCells[i].r += 1;
  }

  uint16_t base = (currentShapeCode < (sizeof(blockColors)/sizeof(blockColors[0])))
                  ? blockColors[currentShapeCode] : rgb565(180,180,180);
  uint16_t ghostCol = dimColor(base, 96);  // ~38% brightness

  for (int i = 0; i < 4; i++) {
    int x = dropCells[i].c * BLOCK_SIZE;
    int y = dropCells[i].r * BLOCK_SIZE;
    tft.drawRect(x, y, BLOCK_SIZE, BLOCK_SIZE, ghostCol);
    if (BLOCK_SIZE >= 4) {
      for (int yy = y + 2; yy <= y + BLOCK_SIZE - 3; yy += 2) {
        tft.drawFastHLine(x + 2, yy, BLOCK_SIZE - 4, ghostCol);
      }
    } else {
      tft.fillRect(x, y, BLOCK_SIZE, BLOCK_SIZE, ghostCol);
    }
  }

  for (int i = 0; i < 4; i++) prevGhost[i] = dropCells[i];
  prevGhostValid = true;
}

void erasePreviousGhost() {
  if (!prevGhostValid) return;
  for (int i = 0; i < 4; i++) {
    int r = prevGhost[i].r, c = prevGhost[i].c;
    if (r < 0 || r >= GRID_HEIGHT || c < 0 || c >= GRID_WIDTH) continue;
    redrawCell(r, c);
  }
  prevGhostValid = false;
}

void redrawCell(int r, int c) {
  byte v = gameGrid[r][c];
  uint8_t idx = v;
  if (idx >= (sizeof(blockColors) / sizeof(blockColors[0]))) idx = 0;
  if (v == 0) {
    drawEmptyCell(r, c);
  } else {
    uint16_t color = blockColors[idx];
    drawBlockWithOutline(r, c, color);
  }
}

bool findActivePieceCluster(Cell outCells[4]) {
  bool visited[GRID_HEIGHT][GRID_WIDTH] = {false};

  bool found = false;
  Cell best4[4];
  int bestMinR = 1000;

  int qR[GRID_WIDTH * GRID_HEIGHT];
  int qC[GRID_WIDTH * GRID_HEIGHT];

  const int dr[4] = {-1, 1, 0, 0};
  const int dc[4] = {0, 0, -1, 1};

  for (int r0 = 0; r0 < GRID_HEIGHT; r0++) {
    for (int c0 = 0; c0 < GRID_WIDTH; c0++) {
      if (visited[r0][c0]) continue;
      if (gameGrid[r0][c0] != currentShapeCode) continue;

      int head = 0, tail = 0;
      qR[tail] = r0; qC[tail] = c0; tail++;
      visited[r0][c0] = true;

      Cell comp[64];
      int compSize = 0;

      while (head < tail) {
        int r = qR[head];
        int c = qC[head];
        head++;

        if (compSize < (int)(sizeof(comp)/sizeof(comp[0]))) comp[compSize++] = (Cell){r, c};

        for (int k = 0; k < 4; k++) {
          int nr = r + dr[k], nc = c + dc[k];
          if (nr < 0 || nr >= GRID_HEIGHT || nc < 0 || nc >= GRID_WIDTH) continue;
          if (visited[nr][nc]) continue;
          if (gameGrid[nr][nc] != currentShapeCode) continue;
          visited[nr][nc] = true;
          qR[tail] = nr; qC[tail] = nc; tail++;
        }
      }

      if (compSize >= 4) {
        // sort by row then col
        for (int i = 0; i < compSize; i++) {
          int bestJ = i;
          for (int j = i + 1; j < compSize; j++) {
            if (comp[j].r < comp[bestJ].r || (comp[j].r == comp[bestJ].r && comp[j].c < comp[bestJ].c)) {
              bestJ = j;
            }
          }
          if (bestJ != i) { Cell t = comp[i]; comp[i] = comp[bestJ]; comp[bestJ] = t; }
        }
        Cell cand4[4]; for (int i = 0; i < 4; i++) cand4[i] = comp[i];
        int minR = cand4[0].r;

        if (!found || minR < bestMinR) {
          for (int i = 0; i < 4; i++) best4[i] = cand4[i];
          bestMinR = minR;
          found = true;
        }
      }
    }
  }

  if (!found) return false;
  for (int i = 0; i < 4; i++) outCells[i] = best4[i];
  return true;
}