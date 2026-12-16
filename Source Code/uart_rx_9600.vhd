library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity uart_rx_9600 is
    Generic (
        CLK_FREQ  : integer := 20_000_000; -- ความถี่ Clock ของบอร์ด (ต้องเท่ากับ TX)
        BAUD_RATE : integer := 9600         -- ความเร็วในการส่ง (ต้องเท่ากับ TX)
    );
    Port (
        i_clk           : in  std_logic;
        i_rst           : in  std_logic;
        i_rx_serial     : in  std_logic;
        o_rx_data_valid : out std_logic;
        o_rx_data       : out std_logic_vector(7 downto 0)
    );
end entity uart_rx_9600;

architecture Behavioral of uart_rx_9600 is
    
    constant CLKS_PER_BIT      : integer := CLK_FREQ / BAUD_RATE;
    -- เราจะ Sample ข้อมูลตรงกลางบิต
    constant HALF_CLKS_PER_BIT : integer := CLKS_PER_BIT / 2;
    
    type t_rx_state is (IDLE, START_BIT, DATA_BITS, STOP_BIT);
    signal r_state : t_rx_state := IDLE;
    
    signal r_clk_count : integer range 0 to CLKS_PER_BIT - 1 := 0;
    signal r_bit_count : integer range 0 to 7 := 0;
    
    signal r_rx_shift_reg  : std_logic_vector(7 downto 0) := (others => '0');
    signal r_rx_data_valid : std_logic := '0';

begin

    o_rx_data_valid <= r_rx_data_valid;
    o_rx_data       <= r_rx_shift_reg;
    
    process(i_clk)
    begin
        if rising_edge(i_clk) then
            if i_rst = '1' then
                r_state     <= IDLE;
                r_clk_count <= 0;
                r_bit_count <= 0;
                r_rx_data_valid <= '0';
                
            else
                -- ปิดสัญญาณ valid หลังจากผ่านไป 1 clock
                r_rx_data_valid <= '0';
                
                case r_state is
                
                    when IDLE =>
                        r_bit_count <= 0;
                        r_clk_count <= 0;
                        -- ตรวจจับ Start Bit (ขอบขาลง)
                        if i_rx_serial = '0' then
                            r_state <= START_BIT;
                        end if;
                        
                    when START_BIT =>
                        -- รอจนถึง "กลางบิต"
                        if r_clk_count < HALF_CLKS_PER_BIT - 1 then
                            r_clk_count <= r_clk_count + 1;
                        else
                            -- เมื่อถึงกลางบิตแล้ว ให้ตรวจสอบว่ายังเป็น '0' (Start Bit) อยู่หรือไม่
                            if i_rx_serial = '0' then
                                r_clk_count <= 0;
                                r_state <= DATA_BITS; -- ถ้าใช่ ก็เริ่มรับข้อมูล
                            else
                                r_state <= IDLE; -- ถ้าไม่ใช่ (อาจเป็น Noise) ให้กลับไป IDLE
                            end if;
                        end if;
                        
                    when DATA_BITS =>
                        -- รอจนครบ 1 bit time
                        if r_clk_count < CLKS_PER_BIT - 1 then
                            r_clk_count <= r_clk_count + 1;
                        else
                            r_clk_count <= 0;
                            -- อ่านค่าและเลื่อนบิต (รับ LSB ก่อน)
                            r_rx_shift_reg <= i_rx_serial & r_rx_shift_reg(7 downto 1);
                            
                            if r_bit_count < 7 then
                                r_bit_count <= r_bit_count + 1;
                            else
                                r_bit_count <= 0;
                                r_state <= STOP_BIT;
                            end if;
                        end if;
                        
                    when STOP_BIT =>
                        -- รอจนครบ 1 bit time (เพื่อข้าม Stop bit)
                        if r_clk_count < CLKS_PER_BIT - 1 then
                            r_clk_count <= r_clk_count + 1;
                        else
                            r_clk_count <= 0;
                            r_rx_data_valid <= '1'; -- แจ้งว่าข้อมูลชุดใหม่พร้อมแล้ว
                            r_state <= IDLE; -- กลับไปรอรับข้อมูลใหม่
                        end if;
                        
                end case;
            end if;
        end if;
    end process;
    
end architecture Behavioral;