library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.tetris_types_pkg.all;

-- =====================================================================
-- Module: Display UART Controller
-- Description: Manages UART communication to Arduino display
--              Serializes game board data for transmission
-- =====================================================================
entity display_uart_controller is
    Port (
        i_clk           : in  STD_LOGIC;
        i_rst           : in  STD_LOGIC;
        
        -- Game state inputs
        i_game_state    : in  T_GAME_FSM;
        i_piece_x       : in  integer range 0 to C_BOARD_W-1;
        i_piece_y       : in  integer range 0 to C_BOARD_H-1;
        i_piece_shape   : in  T_SHAPE;
        i_piece_rot     : in  integer range 0 to 3;
        i_game_over_blink : in STD_LOGIC;
        
        -- Control
        i_start_send    : in  STD_LOGIC;
        o_busy          : out STD_LOGIC;
        
        -- UART interface
        o_uart_tx_start : out STD_LOGIC;
        o_uart_tx_data  : out STD_LOGIC_VECTOR(7 downto 0);
        i_uart_tx_busy  : in  STD_LOGIC;
        
        -- Board Data Interface
        o_display_addr_x : out integer range 0 to C_BOARD_W-1;
        o_display_addr_y : out integer range 0 to C_BOARD_H-1;
        i_display_data_in : in  T_CELL
    );
end display_uart_controller;

architecture Behavioral of display_uart_controller is
    
    constant C_START_BYTE : STD_LOGIC_VECTOR(7 downto 0) := x"FF";
    
    type T_UART_STATE is (
        s_IDLE, 
        s_SEND_START_BYTE, s_WAIT_START_H, s_WAIT_START_L,
        s_SEND_SHAPE_HDR, s_WAIT_SHAPE_H, s_WAIT_SHAPE_L,
        s_CALC_GRID_DATA, s_READ_GRID_DATA, s_SEND_GRID_DATA, s_WAIT_GRID_H, s_WAIT_GRID_L
    );
    
    signal r_uart_state : T_UART_STATE := s_IDLE;
    signal r_uart_is_busy : STD_LOGIC := '0';
    signal r_x_counter : integer range 0 to C_BOARD_W-1 := 0;
    signal r_y_counter : integer range 0 to C_BOARD_H-1 := 0;
    
    signal r_vcell_data : STD_LOGIC_VECTOR(2 downto 0) := C_CELL_EMPTY;

begin

    o_busy <= r_uart_is_busy;
    
    o_display_addr_x <= r_x_counter;
    o_display_addr_y <= r_y_counter;

    UART_STREAM_PROCESS : process(i_clk)
        variable v_cell : T_CELL := C_CELL_EMPTY;
    begin
        if rising_edge(i_clk) then
            o_uart_tx_start <= '0';
            
            case r_uart_state is
                when s_IDLE =>
                    r_x_counter    <= 0;
                    r_y_counter    <= 0;
                    r_uart_is_busy <= '0';
                    if (i_start_send = '1') then
                        r_uart_is_busy <= '1';
                        r_uart_state   <= s_SEND_START_BYTE;
                    end if;

                when s_SEND_START_BYTE =>
                    o_uart_tx_data   <= C_START_BYTE;
                    o_uart_tx_start  <= '1';
                    r_uart_state     <= s_WAIT_START_H;
                    
                when s_WAIT_START_H =>
                    if (i_uart_tx_busy = '1') then
                        r_uart_state <= s_WAIT_START_L;
                    end if;

                when s_WAIT_START_L =>
                    if (i_uart_tx_busy = '0') then
                        r_uart_state <= s_SEND_SHAPE_HDR;
                    end if;

                when s_SEND_SHAPE_HDR =>
                    o_uart_tx_data  <= x"A0" or ("00000" & shape_to_cell(i_piece_shape));
                    o_uart_tx_start <= '1';
                    r_uart_state    <= s_WAIT_SHAPE_H;

                when s_WAIT_SHAPE_H =>
                    if (i_uart_tx_busy = '1') then
                        r_uart_state <= s_WAIT_SHAPE_L;
                    end if;

                when s_WAIT_SHAPE_L =>
                    if (i_uart_tx_busy = '0') then
                        r_uart_state <= s_CALC_GRID_DATA;
                    end if;
                
                when s_CALC_GRID_DATA =>
                    -- Determine cell value
                    if (i_game_state = s_GAME_OVER AND i_game_over_blink = '1') then
                        v_cell := C_CELL_EMPTY;
                    elsif (i_game_state = s_WAIT_FOR_START) then
                        v_cell := C_CELL_EMPTY;
                    elsif (i_game_state = s_GAME_PAUSED) then
                        if piece_covers(r_x_counter, r_y_counter, i_piece_x, i_piece_y, i_piece_shape, i_piece_rot) then
                           v_cell := shape_to_cell(i_piece_shape);
                        else
                           v_cell := i_display_data_in; -- Read data for (r_x, r_y)
                        end if;
                    elsif piece_covers(r_x_counter, r_y_counter, i_piece_x, i_piece_y, i_piece_shape, i_piece_rot) then
                        v_cell := shape_to_cell(i_piece_shape);
                    else
                        v_cell := i_display_data_in; -- Read data for (r_x, r_y)
                    end if;
                    
                    r_vcell_data <= v_cell; -- Store data in a register
                    r_uart_state <= s_READ_GRID_DATA; -- Go to next state
                    
                when s_READ_GRID_DATA =>
                    -- This state does nothing but wait 1 clock.
                    -- This ensures the data in r_vcell_data is stable.
                    -- On the *next* clock, we will send it.
                    r_uart_state <= s_SEND_GRID_DATA;
                    
                when s_SEND_GRID_DATA =>
                    o_uart_tx_data  <= "00000" & r_vcell_data; -- Send the stable data
                    o_uart_tx_start <= '1';
                    r_uart_state    <= s_WAIT_GRID_H;

                when s_WAIT_GRID_H =>
                    if (i_uart_tx_busy = '1') then
                        r_uart_state <= s_WAIT_GRID_L;
                    end if;

                when s_WAIT_GRID_L =>
                    if (i_uart_tx_busy = '0') then
                        if (r_y_counter = C_BOARD_H-1 and r_x_counter = C_BOARD_W-1) then
                            r_uart_state <= s_IDLE;
                        else
                            if (r_x_counter = C_BOARD_W-1) then
                                r_x_counter <= 0;
                                r_y_counter <= r_y_counter + 1;
                            else
                                r_x_counter <= r_x_counter + 1;
                            end if;
                            -- Go back to calculate the *next* cell
                            r_uart_state <= s_CALC_GRID_DATA; 
                        end if;
                    end if;

                when others =>
                    r_uart_state <= s_IDLE;
            end case;
        end if;
    end process;
    
end Behavioral;