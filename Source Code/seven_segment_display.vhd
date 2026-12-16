library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- =====================================================================
-- Module: Seven Segment Display Controller
-- Description: Multiplexed 4-digit 7-segment display driver
--              Displays game score (0-9999)
-- =====================================================================
entity seven_segment_display is
    Generic (
        G_CLK_FREQ : integer := 20_000_000;
        G_REFRESH_RATE_HZ : integer := 1000  -- Refresh rate per digit
    );
    Port (
        i_clk      : in  STD_LOGIC;
        i_rst      : in  STD_LOGIC;
        i_score    : in  integer range 0 to 9999;
        
        o_seg      : out STD_LOGIC_VECTOR(7 downto 0);
        o_common   : out STD_LOGIC_VECTOR(3 downto 0)
    );
end seven_segment_display;

architecture Behavioral of seven_segment_display is
    
    constant C_7SEG_REFRESH_MAX : integer := (G_CLK_FREQ / (G_REFRESH_RATE_HZ * 4)) - 1;
    
    signal r_7seg_refresh_counter : integer range 0 to C_7SEG_REFRESH_MAX := 0;
    signal r_7seg_digit_select : integer range 0 to 3 := 0;
    signal w_digit_to_display : integer range 0 to 9 := 0;
    
    
begin
    
    SEVEN_SEGMENT_PROCESS : process(i_clk)
        variable v_digit_0 : integer range 0 to 9;
        variable v_digit_1 : integer range 0 to 9;
        variable v_digit_2 : integer range 0 to 9;
        variable v_digit_3 : integer range 0 to 9;
    begin
        if rising_edge(i_clk) then
            if i_rst = '1' then
                r_7seg_refresh_counter <= 0;
                r_7seg_digit_select <= 0;
            else
                if (r_7seg_refresh_counter < C_7SEG_REFRESH_MAX) then
                    r_7seg_refresh_counter <= r_7seg_refresh_counter + 1;
                else
                    r_7seg_refresh_counter <= 0;
                    if (r_7seg_digit_select < 3) then
                        r_7seg_digit_select <= r_7seg_digit_select + 1;
                    else
                        r_7seg_digit_select <= 0;
                    end if;
                end if;
                
                v_digit_3 := i_score / 1000;
                v_digit_2 := (i_score mod 1000) / 100;
                v_digit_1 := (i_score mod 100) / 10;
                v_digit_0 := i_score mod 10;
                
                -- Select digit to display
                case r_7seg_digit_select is
                    when 0 => 
                        o_common <= "1110";        
                        w_digit_to_display <= v_digit_0;
                    when 1 => 
                        o_common <= "1101";       
                        w_digit_to_display <= v_digit_1;
                    when 2 => 
                        o_common <= "1011";    
                        w_digit_to_display <= v_digit_2;
                    when 3 => 
                        o_common <= "0111";      
                        w_digit_to_display <= v_digit_3;
                    when others => 
                        o_common <= "1111";         
                        w_digit_to_display <= 0;
                end case;

                case w_digit_to_display is
                    when 0 => o_seg <= "00111111";  
                    when 1 => o_seg <= "00000110";  
                    when 2 => o_seg <= "01011011";  
                    when 3 => o_seg <= "01001111";  
                    when 4 => o_seg <= "01100110";  
                    when 5 => o_seg <= "01101101";  
                    when 6 => o_seg <= "01111101";  
                    when 7 => o_seg <= "00000111";  
                    when 8 => o_seg <= "01111111";  
                    when 9 => o_seg <= "01101111";  
                    when others => o_seg <= "00000000"; 
                end case;
            end if;
        end if;
    end process;
    
end Behavioral;