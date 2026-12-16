library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity UART_Tx is
    Generic (
        G_CLK_FREQ  : integer := 20_000_000;
        G_BAUD_RATE : integer := 115200
    );
    Port ( 
        i_clk      : in  STD_LOGIC;
        i_rst      : in  STD_LOGIC;
        i_tx_start : in  STD_LOGIC;
        i_data_in  : in  STD_LOGIC_VECTOR(7 downto 0);
        o_tx_serial: out STD_LOGIC := '1';
        o_tx_busy  : out STD_LOGIC := '0'
    );
end UART_Tx;

architecture Behavioral of UART_Tx is
    constant C_CLK_PER_BIT : integer := G_CLK_FREQ / G_BAUD_RATE;
    type state_type is (s_IDLE, s_START_BIT, s_DATA_BITS, s_STOP_BIT);
    signal r_state : state_type := s_IDLE;
    signal r_clk_counter : integer range 0 to C_CLK_PER_BIT - 1 := 0;
    signal r_bit_index   : integer range 0 to 7 := 0;
    signal r_data_buffer : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');
begin
    process(i_clk, i_rst)
    begin
        if (i_rst = '1') then
            r_state <= s_IDLE;
            r_clk_counter <= 0;
            r_bit_index <= 0;
            o_tx_busy <= '0';
            o_tx_serial <= '1';
        elsif (rising_edge(i_clk)) then
            case r_state is
                when s_IDLE =>
                    o_tx_serial <= '1';
                    o_tx_busy <= '0';
                    r_clk_counter <= 0;
                    r_bit_index <= 0;
                    if (i_tx_start = '1') then
                        r_data_buffer <= i_data_in;
                        o_tx_busy <= '1';
                        r_state <= s_START_BIT;
                    end if;
                when s_START_BIT =>
                    o_tx_serial <= '0';
                    if (r_clk_counter = (C_CLK_PER_BIT - 1)) then
                        r_clk_counter <= 0;
                        r_state <= s_DATA_BITS;
                    else
                        r_clk_counter <= r_clk_counter + 1;
                    end if;
                when s_DATA_BITS =>
                    o_tx_serial <= r_data_buffer(r_bit_index);
                    if (r_clk_counter = (C_CLK_PER_BIT - 1)) then
                        r_clk_counter <= 0;
                        if (r_bit_index = 7) then
                            r_bit_index <= 0;
                            r_state <= s_STOP_BIT;
                        else
                            r_bit_index <= r_bit_index + 1;
                        end if;
                    else
                        r_clk_counter <= r_clk_counter + 1;
                    end if;
                when s_STOP_BIT =>
                    o_tx_serial <= '1';
                    if (r_clk_counter = (C_CLK_PER_BIT - 1)) then
                        r_clk_counter <= 0;
                        r_state <= s_IDLE;
                    else
                        r_clk_counter <= r_clk_counter + 1;
                    end if;
            end case;
        end if;
    end process;
end Behavioral;