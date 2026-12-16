library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.tetris_types_pkg.all;

-- =====================================================================
-- Module: Tetris Top Level (Refactored)
-- Description: Top-level integration of all Tetris game modules
--              Clean modular design for easy connection to other systems
-- =====================================================================
entity tetris_top is
    Port ( 
        i_clk         : in  STD_LOGIC;
        
        -- Control inputs (MODIFIED TO BUS)
        i_buttons     : in  STD_LOGIC_VECTOR(5 downto 0); -- [5]=L, [4]=R, [3]=Rot, [2]=HD, [1]=Rdy, [0]=Pause
        
        i_sw_single_player : in STD_LOGIC;
        i_sw_music    : in  STD_LOGIC;
        
        -- Display UART (to Arduino @ 115200 baud)
        o_arduino_uart_tx : out STD_LOGIC;
        
        -- Multiplayer UART (FPGA-to-FPGA @ 9600 baud)
        i_fpga_uart_rx    : in  STD_LOGIC;
        o_fpga_uart_tx    : out STD_LOGIC;
        
        -- 7-Segment Display (MODIFIED TO BUS)
        o_seg     : out STD_LOGIC_VECTOR(7 downto 0); -- [7]=p, [6]=g, [5]=f, [4]=e, [3]=d, [2]=c, [1]=b, [0]=a
        o_common  : out STD_LOGIC_VECTOR(3 downto 0);
        
        -- Debug LEDs
        o_led_my_ready    : out STD_LOGIC;
        o_led_other_ready : out STD_LOGIC;
        o_led_my_pause    : out STD_LOGIC;
        o_led_other_pause : out STD_LOGIC;
        
        -- Audio output
        o_buzzer_out  : out STD_LOGIC
    );
end tetris_top;

architecture Behavioral of tetris_top is

    -- Global reset
    signal i_rst : STD_LOGIC := '0';

    -- =========================================================================
    -- Component Declarations
    -- =========================================================================
    
    -- UART Tx for Arduino Display @ 115200
    component UART_Tx is
        Generic ( G_CLK_FREQ  : integer := 20_000_000; G_BAUD_RATE : integer := 115200 );
        Port ( i_clk : in STD_LOGIC; i_rst : in STD_LOGIC;
               i_tx_start : in STD_LOGIC; i_data_in : in STD_LOGIC_VECTOR(7 downto 0);
               o_tx_serial: out STD_LOGIC; o_tx_busy : out STD_LOGIC );
    end component;
    
    -- UART Tx for FPGA @ 9600
    component uart_tx_9600 is
        Generic ( CLK_FREQ : integer; BAUD_RATE : integer );
        Port ( i_clk : in std_logic; i_rst : in std_logic; 
               i_tx_data : in std_logic_vector(7 downto 0);
               i_tx_start : in std_logic; o_tx_serial : out std_logic; 
               o_tx_busy : out std_logic );
    end component uart_tx_9600;

    -- UART Rx for FPGA @ 9600
    component uart_rx_9600 is
        Generic ( CLK_FREQ : integer; BAUD_RATE : integer );
        Port ( i_clk : in std_logic; i_rst : in std_logic; 
               i_rx_serial : in std_logic;
               o_rx_data_valid : out std_logic; 
               o_rx_data : out std_logic_vector(7 downto 0) );
    end component uart_rx_9600;
    
    -- =========================================================================
    -- Inter-module Signals
    -- =========================================================================
    
    -- Game Engine outputs
    signal w_game_state    : T_GAME_FSM;
    signal w_score         : integer range 0 to 9999;
    signal w_piece_x       : integer range 0 to C_BOARD_W-1;
    signal w_piece_y       : integer range 0 to C_BOARD_H-1;
    signal w_piece_shape   : T_SHAPE;
    signal w_piece_rot     : integer range 0 to 3;
    signal w_game_over_blink : STD_LOGIC;
    signal w_send_display  : STD_LOGIC;
    signal w_display_busy  : STD_LOGIC;
    signal w_sfx_trigger   : integer range 0 to 2;
    
    -- Board Data Interface signals
    signal w_display_addr_x : integer range 0 to C_BOARD_W-1;
    signal w_display_addr_y : integer range 0 to C_BOARD_H-1;
    signal w_display_data   : T_CELL;

    -- Multiplayer signals
    signal w_my_ready      : STD_LOGIC;
    signal w_my_pause      : STD_LOGIC;
    signal w_other_ready   : STD_LOGIC;
    signal w_other_pause   : STD_LOGIC;
    signal w_force_pause   : STD_LOGIC;
    signal w_garbage_send  : integer range 0 to 4;
    signal w_garbage_received : integer range 0 to 4;
    
    -- Display UART signals
    signal w_display_uart_tx_start : STD_LOGIC;
    signal w_display_uart_tx_data  : STD_LOGIC_VECTOR(7 downto 0);
    signal w_display_uart_tx_busy  : STD_LOGIC;
    
    -- FPGA UART signals
    signal w_fpga_tx_start    : std_logic;
    signal w_fpga_tx_data     : std_logic_vector(7 downto 0);
    signal w_fpga_tx_busy     : std_logic;
    signal w_fpga_rx_data_valid : std_logic;
    signal w_fpga_rx_data       : std_logic_vector(7 downto 0);

begin

    -- =========================================================================
    -- Module Instantiations
    -- =========================================================================
    
    -- -------------------------------------------------------------------------
    -- GAME ENGINE
    -- -------------------------------------------------------------------------
    game_engine_inst : entity work.tetris_game_engine
        Generic map (
            G_GRAVITY_MAX => 9_999_999,
            G_DEBOUNCE_MAX => 400_000
        )
        Port map (
            i_clk           => i_clk,
            i_rst           => i_rst,
            i_buttons       => i_buttons,
            i_sw_single_player => i_sw_single_player,
            
            -- Multiplayer
            i_other_ready   => w_other_ready,
            i_other_pause   => w_other_pause,
            i_force_pause   => w_force_pause,
            i_garbage_count => w_garbage_received,
            
            o_my_ready      => w_my_ready,
            o_my_pause      => w_my_pause,
            o_garbage_send  => w_garbage_send,
            
            -- Game state
            o_game_state    => w_game_state,
            o_score         => w_score,
            o_game_over_blink => w_game_over_blink,
            
            -- Current piece
            o_piece_x       => w_piece_x,
            o_piece_y       => w_piece_y,
            o_piece_shape   => w_piece_shape,
            o_piece_rot     => w_piece_rot,
            
            -- Communication
            o_send_display  => w_send_display,
            i_display_busy  => w_display_busy,
            
            -- Sound effects
            o_sfx_trigger   => w_sfx_trigger,
            
            -- Board Data Interface
            i_display_addr_x => w_display_addr_x,
            i_display_addr_y => w_display_addr_y,
            o_display_data_out => w_display_data
        );

    -- -------------------------------------------------------------------------
    -- DISPLAY UART CONTROLLER
    -- -------------------------------------------------------------------------
    display_uart_inst : entity work.display_uart_controller
        Port map (
            i_clk           => i_clk,
            i_rst           => i_rst,
            
            -- Game state
            i_game_state    => w_game_state,
            i_piece_x       => w_piece_x,
            i_piece_y       => w_piece_y,
            i_piece_shape   => w_piece_shape,
            i_piece_rot     => w_piece_rot,
            i_game_over_blink => w_game_over_blink,
            
            -- Control
            i_start_send    => w_send_display,
            o_busy          => w_display_busy,
            
            -- UART
            o_uart_tx_start => w_display_uart_tx_start,
            o_uart_tx_data  => w_display_uart_tx_data,
            i_uart_tx_busy  => w_display_uart_tx_busy,
            
            -- Board Data Interface
            o_display_addr_x => w_display_addr_x,
            o_display_addr_y => w_display_addr_y,
            i_display_data_in => w_display_data
        );

    -- -------------------------------------------------------------------------
    -- FPGA-TO-FPGA COMMUNICATION CONTROLLER
    -- -------------------------------------------------------------------------
    fpga_comm_inst : entity work.fpga_comm_controller
        Port map (
            i_clk           => i_clk,
            i_rst           => i_rst,
            i_my_ready      => w_my_ready,
            i_my_pause      => w_my_pause,
            i_game_state    => w_game_state,
            i_garbage_send  => w_garbage_send,
            o_other_ready   => w_other_ready,
            o_other_pause   => w_other_pause,
            o_force_pause   => w_force_pause,
            o_garbage_received => w_garbage_received,
            o_uart_tx_start => w_fpga_tx_start,
            o_uart_tx_data  => w_fpga_tx_data,
            i_uart_tx_busy  => w_fpga_tx_busy,
            i_uart_rx_data_valid => w_fpga_rx_data_valid,
            i_uart_rx_data  => w_fpga_rx_data
        );

    -- -------------------------------------------------------------------------
    -- SEVEN SEGMENT DISPLAY
    -- -------------------------------------------------------------------------
    seven_seg_inst : entity work.seven_segment_display
        Generic map (
            G_CLK_FREQ => 20_000_000,
            G_REFRESH_RATE_HZ => 1000
        )
        Port map (
            i_clk      => i_clk,
            i_rst      => i_rst,
            i_score    => w_score,
            o_seg      => o_seg,
            o_common   => o_common
        );

    -- -------------------------------------------------------------------------
    -- AUDIO CONTROLLER
    -- -------------------------------------------------------------------------
    audio_inst : entity work.tetris_audio_controller
        Generic map (
            G_CLK_FREQ => 20_000_000
        )
        Port map (
            i_clk         => i_clk,
            i_rst         => i_rst,
            i_sw_music    => i_sw_music,
            i_game_state  => w_game_state,
            i_sfx_trigger => w_sfx_trigger,
            i_uart_busy   => w_display_busy,
            o_buzzer_out  => o_buzzer_out
        );

    -- -------------------------------------------------------------------------
    -- UART MODULES (External components)
    -- -------------------------------------------------------------------------
    
    -- Arduino Display UART TX @ 115200
    Arduino_UART_Tx_Unit : entity work.UART_Tx
        Port map (
            i_clk       => i_clk,
            i_rst       => i_rst,
            i_tx_start  => w_display_uart_tx_start,
            i_data_in   => w_display_uart_tx_data,
            o_tx_serial => o_arduino_uart_tx,
            o_tx_busy   => w_display_uart_tx_busy
        );
        
    -- FPGA-to-FPGA UART TX @ 9600
    FPGA_UART_Tx_Unit : entity work.uart_tx_9600
        Generic map (
            CLK_FREQ => 20_000_000,
            BAUD_RATE => 9600
        )
        Port map (
            i_clk       => i_clk,
            i_rst       => i_rst,
            i_tx_data   => w_fpga_tx_data,
            i_tx_start  => w_fpga_tx_start,
            o_tx_serial => o_fpga_uart_tx,
            o_tx_busy   => w_fpga_tx_busy
        );

    -- FPGA-to-FPGA UART RX @ 9600
    FPGA_UART_Rx_Unit : entity work.uart_rx_9600
        Generic map (
            CLK_FREQ => 20_000_000,
            BAUD_RATE => 9600
        )
        Port map (
            i_clk           => i_clk,
            i_rst           => i_rst,
            i_rx_serial     => i_fpga_uart_rx,
            o_rx_data_valid => w_fpga_rx_data_valid,
            o_rx_data       => w_fpga_rx_data
        );

    -- =========================================================================
    -- Debug LED Outputs
    -- =========================================================================
    o_led_my_ready    <= w_my_ready;
    o_led_other_ready <= w_other_ready;
    o_led_my_pause    <= w_my_pause;
    o_led_other_pause <= w_other_pause;
    
end Behavioral;