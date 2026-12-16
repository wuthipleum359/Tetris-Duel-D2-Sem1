library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity uart_tx_9600 is
    Generic (
        CLK_FREQ  : integer := 20_000_000; -- ความถี่ Clock ของบอร์ด (เช่น 50 MHz)
        BAUD_RATE : integer := 9600         -- ความเร็วในการส่ง (เช่น 9600 bps)
    );
    Port (
        i_clk        : in  std_logic;
        i_rst        : in  std_logic;
        i_tx_data    : in  std_logic_vector(7 downto 0);
        i_tx_start   : in  std_logic;
        o_tx_serial  : out std_logic;
        o_tx_busy    : out std_logic
    
    );
end entity uart_tx_9600;

architecture Behavioral of uart_tx_9600 is
    -- คำนวณจำนวน Clock ที่ต้องนับต่อ 1 บิต
    constant CLKS_PER_BIT : integer := CLK_FREQ / BAUD_RATE;
    -- State machine
    type   t_tx_state is (IDLE, START_BIT, DATA_BITS, STOP_BIT);
    signal r_state      : t_tx_state := IDLE;
    -- ตัวนับ
    signal r_clk_count  : integer range 0 to CLKS_PER_BIT - 1 := 0;
    signal r_bit_count  : integer range 0 to 7 := 0;
    -- Shift register สำหรับเก็บข้อมูล (1 Start + 8 Data + 1 Stop)
    signal r_tx_shift_reg : std_logic_vector(9 downto 0) := (others => '1');
    signal r_tx_busy    : std_logic := '0';

begin

    o_tx_busy   <= r_tx_busy;
    o_tx_serial <= r_tx_shift_reg(0); -- ส่งบิต LSB ออกไปก่อนเสมอ
    
    process(i_clk)
    begin
        if rising_edge(i_clk) then
            if i_rst = '1' then
                r_state     <= IDLE;
                r_clk_count <= 0;
                r_bit_count <= 0;
                r_tx_busy   <= '0';
                r_tx_shift_reg <= (others => '1');
            else
                case r_state is
                    
                    when IDLE =>
                        r_tx_busy <= '0';
                        r_clk_count <= 0;
                        r_bit_count <= 0;
                        r_tx_shift_reg <= (others => '1');
                        if i_tx_start = '1' then
                            -- เมื่อมีคำสั่งเริ่มส่ง:
                            -- โหลดข้อมูลเข้า Shift Register
                            -- (Stop bit | Data bits | Start bit)
                            r_tx_shift_reg <= '1' & i_tx_data & '0';
                            r_tx_busy <= '1';
                            r_state   <= START_BIT;
                        end if;
                    when START_BIT =>
                        -- รอจนนับครบ 1 bit time
                        if r_clk_count < CLKS_PER_BIT - 1 then
                            r_clk_count <= r_clk_count + 1;
                        else
                            r_clk_count <= 0;
                            r_tx_shift_reg <= '1' & r_tx_shift_reg(9 downto 1); -- เลื่อนบิต
                            r_state <= DATA_BITS;
                        end if;
                        
                    when DATA_BITS =>
                        -- รอจนนับครบ 1 bit time
                        if r_clk_count < CLKS_PER_BIT - 1 then
                            r_clk_count <= r_clk_count + 1;
                        else
                            r_clk_count <= 0;
                            r_tx_shift_reg <= '1' & r_tx_shift_reg(9 downto 1); -- เลื่อนบิต
                            
                            if r_bit_count < 7 then
                                
                                r_bit_count <= r_bit_count + 1;
                            else
                                r_bit_count <= 0;
                                r_state <= STOP_BIT;
                            end if;
                        end if;
                        
                    when STOP_BIT =>
                        -- รอจนนับครบ 1 bit time
                        if r_clk_count < CLKS_PER_BIT - 1 then
                            r_clk_count <= r_clk_count + 1;
                        else
                            r_clk_count <= 0;
                            r_state <= IDLE; -- ส่งเสร็จแล้ว กลับไป IDLE
                            r_tx_busy <= '0';
                        end if;
                        
                end case;
            end if;
        end if;
    end process;

end architecture Behavioral;