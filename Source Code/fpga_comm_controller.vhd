library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.tetris_types_pkg.all;

-- =====================================================================
-- Module: FPGA-to-FPGA Communication Controller
-- Description: Handles multiplayer communication between two FPGAs
--              Manages ready, pause, game over, and garbage signals
-- =====================================================================
entity fpga_comm_controller is
    Port (
        i_clk           : in  STD_LOGIC;
        i_rst           : in  STD_LOGIC;
        
        -- Status inputs
        i_my_ready      : in  STD_LOGIC;
        i_my_pause      : in  STD_LOGIC;
        i_game_state    : in  T_GAME_FSM;
        i_garbage_send  : in  integer range 0 to 4;
        
        -- Status outputs
        o_other_ready   : out STD_LOGIC;
        o_other_pause   : out STD_LOGIC;
        o_force_pause   : out STD_LOGIC;
        o_garbage_received : out integer range 0 to 4;
        
        -- UART TX interface
        o_uart_tx_start : out std_logic;
        o_uart_tx_data  : out std_logic_vector(7 downto 0);
        i_uart_tx_busy  : in  std_logic;
        
        -- UART RX interface
        i_uart_rx_data_valid : in  std_logic;
        i_uart_rx_data  : in  std_logic_vector(7 downto 0)
    );
end fpga_comm_controller;

architecture Behavioral of fpga_comm_controller is
    
    -- Command constants
    constant CMD_READY_ON  : std_logic_vector(7 downto 0) := x"C1";
    constant CMD_READY_OFF : std_logic_vector(7 downto 0) := x"C0";
    constant CMD_PAUSE_ON  : std_logic_vector(7 downto 0) := x"D1";
    constant CMD_PAUSE_OFF : std_logic_vector(7 downto 0) := x"D0";
    constant CMD_GAME_OVER : std_logic_vector(7 downto 0) := x"F1";
    constant CMD_SEND_GARBAGE_1 : std_logic_vector(7 downto 0) := x"B1";
    constant CMD_SEND_GARBAGE_2 : std_logic_vector(7 downto 0) := x"B2";
    constant CMD_SEND_GARBAGE_3 : std_logic_vector(7 downto 0) := x"B3";
    constant CMD_SEND_GARBAGE_4 : std_logic_vector(7 downto 0) := x"B4";
    
    -- RX signals
    signal r_other_ready : std_logic := '0';
    signal r_other_pause : std_logic := '0';
    
    -- TX FSM
    type t_fpga_tx_state is (FPGA_TX_WAIT, FPGA_TX_SEND);
    signal r_fpga_tx_state : t_fpga_tx_state := FPGA_TX_WAIT;
    signal r_tx_selector   : unsigned(1 downto 0) := (others => '0');
    signal r_garbage_to_send : integer range 0 to 4 := 0;
    
begin

    o_other_ready <= r_other_ready;
    o_other_pause <= r_other_pause;
    
    -- =====================================================================
    -- UART RX PROCESS
    -- =====================================================================
    p_fpga_uart_rx : process(i_clk)
    begin
        if rising_edge(i_clk) then
            
            o_force_pause <= '0';
            o_garbage_received <= 0;
            
            if i_rst = '1' then
                 r_other_ready <= '0';
                 r_other_pause <= '0';
            else
                if i_uart_rx_data_valid = '1' then
                    if i_uart_rx_data = CMD_READY_ON then
                        r_other_ready <= '1';
                    elsif i_uart_rx_data = CMD_READY_OFF then
                        r_other_ready <= '0';
                    elsif i_uart_rx_data = CMD_PAUSE_ON then
                        r_other_pause <= '1';
                    elsif i_uart_rx_data = CMD_PAUSE_OFF then
                        r_other_pause <= '0';
                    elsif i_uart_rx_data = CMD_GAME_OVER then
                        o_force_pause <= '1';
                    elsif i_uart_rx_data = CMD_SEND_GARBAGE_1 then
                        o_garbage_received <= 1;
                    elsif i_uart_rx_data = CMD_SEND_GARBAGE_2 then
                        o_garbage_received <= 2;
                    elsif i_uart_rx_data = CMD_SEND_GARBAGE_3 then
                        o_garbage_received <= 3;
                    elsif i_uart_rx_data = CMD_SEND_GARBAGE_4 then
                        o_garbage_received <= 4;
                    end if;
                end if;
            end if;
        end if;
    end process p_fpga_uart_rx;

    -- =====================================================================
    -- UART TX PROCESS
    -- =====================================================================
    p_fpga_uart_tx : process(i_clk)
    begin
        if rising_edge(i_clk) then
            if i_rst = '1' then
                r_fpga_tx_state <= FPGA_TX_WAIT;
                o_uart_tx_start <= '0';
                o_uart_tx_data  <= (others => '0');
                r_tx_selector   <= (others => '0');
                r_garbage_to_send <= 0;
            else
                o_uart_tx_start <= '0';
                
                -- Latch garbage send pulse
                if i_garbage_send > 0 then
                    r_garbage_to_send <= i_garbage_send;
                end if;
                
                case r_fpga_tx_state is
                    when FPGA_TX_WAIT =>
                        if i_uart_tx_busy = '0' then
                            
                            if r_tx_selector = 0 then -- Ready status
                                if i_my_ready = '1' then
                                    o_uart_tx_data <= CMD_READY_ON;
                                else
                                    o_uart_tx_data <= CMD_READY_OFF;
                                end if;
                                
                            elsif r_tx_selector = 1 then -- Pause status
                                if (i_my_pause = '1') OR (i_game_state = s_GAME_OVER) then
                                    o_uart_tx_data <= CMD_PAUSE_ON;
                                else
                                    o_uart_tx_data <= CMD_PAUSE_OFF;
                                end if;
                                
                            elsif r_tx_selector = 2 then -- Game over status
                                if (i_game_state = s_GAME_OVER) then
                                    o_uart_tx_data <= CMD_GAME_OVER;
                                else
                                    if i_my_pause = '1' then
                                        o_uart_tx_data <= CMD_PAUSE_ON;
                                    else
                                        o_uart_tx_data <= CMD_PAUSE_OFF;
                                    end if;
                                end if;
                                
                            else -- r_tx_selector = 3: Garbage status
                                if r_garbage_to_send = 1 then
                                    o_uart_tx_data <= CMD_SEND_GARBAGE_1;
                                elsif r_garbage_to_send = 2 then
                                    o_uart_tx_data <= CMD_SEND_GARBAGE_2;
                                elsif r_garbage_to_send = 3 then
                                    o_uart_tx_data <= CMD_SEND_GARBAGE_3;
                                elsif r_garbage_to_send = 4 then
                                    o_uart_tx_data <= CMD_SEND_GARBAGE_4;
                                else
                                    o_uart_tx_data <= CMD_READY_OFF;
                                end if;
                                r_garbage_to_send <= 0;
                            end if;
                            
                            r_fpga_tx_state <= FPGA_TX_SEND;
                        end if;
                        
                    when FPGA_TX_SEND =>
                        o_uart_tx_start <= '1';
                        if i_uart_tx_busy = '0' then
                            if r_tx_selector = 3 then
                                r_tx_selector <= (others => '0');
                            else
                                r_tx_selector <= r_tx_selector + 1;
                            end if;
                            
                            r_fpga_tx_state <= FPGA_TX_WAIT;
                        end if;
                        
                end case;
            end if;
        end if;
    end process;
    
end Behavioral;
