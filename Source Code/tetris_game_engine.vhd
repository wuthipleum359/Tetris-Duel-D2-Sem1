library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.tetris_types_pkg.all;

-- =====================================================================
-- Module: Tetris Game Engine
-- Description: Core game logic including piece movement, collision
--              detection, line clearing, and garbage handling
-- =====================================================================
entity tetris_game_engine is
    Generic (
        G_GRAVITY_MAX : integer := 9_999_999;
        G_DEBOUNCE_MAX : integer := 400_000
    );
    Port (
        i_clk           : in  STD_LOGIC;
        i_rst           : in  STD_LOGIC;
        
        -- Control inputs (MODIFIED TO BUS)
        i_buttons       : in  STD_LOGIC_VECTOR(5 downto 0); -- [5]=L, [4]=R, [3]=Rot, [2]=HD, [1]=Rdy, [0]=Pause
        i_sw_single_player : in STD_LOGIC;
        
        -- Multiplayer signals
        i_other_ready   : in  STD_LOGIC;
        i_other_pause   : in  STD_LOGIC;
        i_force_pause   : in  STD_LOGIC;
        i_garbage_count : in  integer range 0 to 4;
        
        o_my_ready      : out STD_LOGIC;
        o_my_pause      : out STD_LOGIC;
        o_garbage_send  : out integer range 0 to 4;
        
        -- Game state outputs
        o_game_state    : out T_GAME_FSM;
        o_score         : out integer range 0 to 9999;
        o_game_over_blink : out STD_LOGIC;
        
        
        -- Current piece info
        o_piece_x       : out integer range 0 to C_BOARD_W-1;
        o_piece_y       : out integer range 0 to C_BOARD_H-1;
        o_piece_shape   : out T_SHAPE;
        o_piece_rot     : out integer range 0 to 3;
        
        -- Communication triggers
        o_send_display  : out STD_LOGIC;
        i_display_busy  : in  STD_LOGIC;
        
        -- Sound effect triggers
        o_sfx_trigger   : out integer range 0 to 2;  -- 0=none, 1=line_clear, 2=game_over
        
        -- Board Data Interface
        i_display_addr_x : in  integer range 0 to C_BOARD_W-1;
        i_display_addr_y : in  integer range 0 to C_BOARD_H-1;
        o_display_data_out : out T_CELL
    );
end tetris_game_engine;

architecture Behavioral of tetris_game_engine is
    
    -- Game board
    signal r_game_board : T_RAM_Type := (others => (others => C_CELL_EMPTY));
    signal r_occ_board  : T_OCC_Type := (others => (others => '0'));
    
    -- Piece state
    signal r_square_x : integer range 0 to C_BOARD_W-1 := 4;
    signal r_square_y : integer range 0 to C_BOARD_H-1 := 0;
    signal r_frame_x  : integer range 0 to C_BOARD_W-1 := 4;
    signal r_frame_y  : integer range 0 to C_BOARD_H-1 := 0;
    signal r_falling_shape   : T_SHAPE := s_SHAPE_T;
    signal r_rotation_state  : integer range 0 to 3 := 0;
    
    -- Game FSM
    signal r_game_state : T_GAME_FSM := s_WAIT_FOR_START;
    
    -- Gravity
    signal r_gravity_counter : integer range 0 to G_GRAVITY_MAX := 0;
    signal w_gravity_trigger : STD_LOGIC := '0';
    
    -- Button debouncing
    signal r_btn_l_prev      : STD_LOGIC := '0';
    signal r_btn_r_prev      : STD_LOGIC := '0';
    signal r_btn_ready_prev  : STD_LOGIC := '0';
    signal r_btn_pause_prev  : STD_LOGIC := '0';
    
    signal r_debounce_counter_rot : integer range 0 to G_DEBOUNCE_MAX := 0;
    signal r_btn_rot_debounced    : STD_LOGIC := '0';
    signal r_btn_rot_prev         : STD_LOGIC := '0';
    signal w_rotate_pulse         : STD_LOGIC := '0';
    
    signal r_debounce_counter_hd  : integer range 0 to G_DEBOUNCE_MAX := 0;
    signal r_btn_hd_debounced     : STD_LOGIC := '0';
    signal r_btn_hd_prev          : STD_LOGIC := '0';
    signal w_hard_drop_pulse      : STD_LOGIC := '0';
    
    -- Line clearing
    signal r_check_x_counter  : integer range 0 to C_BOARD_W := 0;
    signal r_clear_y_counter  : integer range 0 to C_BOARD_H-1 := 0;
    signal r_check_y_row      : integer range -1 to C_BOARD_H-1 := C_BOARD_H-1;
    signal r_line_is_full     : std_logic := '0';
    signal r_lines_cleared_this_turn : integer range 0 to 4 := 0;
    
    -- Random generation
    signal r_seed_counter : unsigned(15 downto 0) := (others => '0');
    signal r_lfsr_3bit : std_logic_vector(2 downto 0) := "101";
    
    -- Multiplayer
    signal r_my_ready    : std_logic := '0';
    signal r_my_pause    : std_logic := '0';
    signal r_garbage_to_add_count : integer range 0 to 10 := 0;
    
    -- Score
    signal r_score : integer range 0 to 9999 := 0;
    
    -- Game over blink
    constant C_BLINK_TIMER_MAX : integer := 10_000_000;
    signal r_game_over_blink_counter : integer range 0 to C_BLINK_TIMER_MAX := 0;
    signal r_game_over_blink_state : STD_LOGIC := '0';
    
    -- Display trigger
    signal w_start_display_send : STD_LOGIC := '0';

begin

    -- Board Data Output Assignment
    o_display_data_out <= r_game_board(i_display_addr_y)(i_display_addr_x);

    -- Output assignments
    o_piece_x    <= r_frame_x;
    o_piece_y    <= r_frame_y;
    o_piece_shape <= r_falling_shape;
    o_piece_rot  <= r_rotation_state;
    o_game_state <= r_game_state;
    o_score      <= r_score;
    o_my_ready   <= r_my_ready;
    o_my_pause   <= r_my_pause;
    o_send_display <= w_start_display_send;
    o_game_over_blink <= r_game_over_blink_state;

    -- =====================================================================
    -- SEED COUNTER (for random generation)
    -- =====================================================================
    SEED_COUNTER_PROCESS : process(i_clk)
    begin
        if rising_edge(i_clk) then
            r_seed_counter <= r_seed_counter + 1;
        end if;
    end process;
    
    -- =====================================================================
    -- GRAVITY PROCESS
    -- =====================================================================
    GRAVITY_PROCESS : process(i_clk)
    begin
        if rising_edge(i_clk) then
            w_gravity_trigger <= '0';
            if (r_game_state = s_GAME_FALLING) OR
               (r_game_state = s_GAME_HARD_DROP_SEARCH) then
                
                if (r_gravity_counter = G_GRAVITY_MAX) then
                    r_gravity_counter <= 0;
                    w_gravity_trigger <= '1';
                else
                    r_gravity_counter <= r_gravity_counter + 1;
                end if;
            else
                r_gravity_counter <= 0;
            end if;
        end if;
    end process;
    
    -- =====================================================================
    -- BUTTON DEBOUNCING
    -- =====================================================================
    DEBOUNCE_PROCESS_ROT : process(i_clk)
    begin
        if rising_edge(i_clk) then
            if (i_buttons(3) /= r_btn_rot_debounced) then 
                if (r_debounce_counter_rot = G_DEBOUNCE_MAX) then
                    r_btn_rot_debounced <= i_buttons(3); 
                    r_debounce_counter_rot <= 0;
                else
                    r_debounce_counter_rot <= r_debounce_counter_rot + 1;
                end if;
            else
                r_debounce_counter_rot <= 0;
            end if;
        end if;
    end process;
    
    DEBOUNCE_PROCESS_HD : process(i_clk)
    begin
        if rising_edge(i_clk) then
            if (i_buttons(2) /= r_btn_hd_debounced) then
                if (r_debounce_counter_hd = G_DEBOUNCE_MAX) then
                    r_btn_hd_debounced <= i_buttons(2);
                    r_debounce_counter_hd <= 0;
                else
                    r_debounce_counter_hd <= r_debounce_counter_hd + 1;
                end if;
            else
                r_debounce_counter_hd <= 0;
            end if;
        end if;
    end process;
    
    -- =====================================================================
    -- MAIN GAME STATE MACHINE (MODIFIED TO READ FROM BUS)
    -- =====================================================================
    GAME_STATE_PROCESS : process(i_clk)
        variable v_next_rot   : integer range 0 to 3;
        variable v_game_over  : boolean;
        variable v_next_shape : T_SHAPE;
        variable v_rand_idx  : integer range 0 to 6;
        variable v_next_lfsr : std_logic_vector(2 downto 0);
        variable v_feedback  : std_logic;
        variable v_jumbled_lfsr : std_logic_vector(2 downto 0);
        variable v_next_my_pause : std_logic;
        
        variable v_hole_x : integer range 0 to C_BOARD_W-1;
        variable v_garbage_line : T_RAM_ROW;
        variable v_garbage_occ : T_OCC_ROW;
    begin
        if rising_edge(i_clk) then
            -- Reset pulse signals
            o_sfx_trigger <= 0;
            w_start_display_send <= '0';
            o_garbage_send <= 0;
            
            -- Handle incoming garbage
            if i_garbage_count > 0 then
                if (r_garbage_to_add_count + i_garbage_count) > 10 then
                    r_garbage_to_add_count <= 10;
                else
                    r_garbage_to_add_count <= r_garbage_to_add_count + i_garbage_count;
                end if;
            end if;
            
            v_next_my_pause := r_my_pause;

            -- Pause button handling
            if (r_game_state /= s_WAIT_FOR_START) AND
               (r_game_state /= s_GAME_OVER) then
            
                if (i_buttons(0) = '1' AND r_btn_pause_prev = '0') then
                    v_next_my_pause := not r_my_pause;
                end if;
                r_btn_pause_prev <= i_buttons(0);
                
            else
                r_btn_pause_prev <= '0';
            end if;

            if (i_force_pause = '1') then
                v_next_my_pause := '1';
            end if;
            
            -- Ready button handling
            if (r_game_state = s_WAIT_FOR_START) OR
               (r_game_state = s_GAME_PAUSED) OR
               (r_game_state = s_GAME_OVER) then
                
                if (i_buttons(1) = '1' AND r_btn_ready_prev = '0') then
                     r_my_ready <= not r_my_ready;
                end if;
                r_btn_ready_prev <= i_buttons(1);
            else
                 r_btn_ready_prev <= '0';
            end if;

            -- Movement button edge detection
            r_btn_l_prev <= i_buttons(5); 
            r_btn_r_prev <= i_buttons(4);
            
            w_rotate_pulse <= '0';
            if (r_btn_rot_debounced = '1' AND r_btn_rot_prev = '0') then
                w_rotate_pulse <= '1';
            end if;
            r_btn_rot_prev <= r_btn_rot_debounced;
            
            w_hard_drop_pulse <= '0';
            if (r_btn_hd_debounced = '1' AND r_btn_hd_prev = '0') then
                w_hard_drop_pulse <= '1';
            end if;
            r_btn_hd_prev <= r_btn_hd_debounced;
            
            -- Update LFSR on button press
            if (w_rotate_pulse = '1') OR (w_hard_drop_pulse = '1') OR
               (i_buttons(5) = '1' AND r_btn_l_prev = '0') OR
               (i_buttons(4) = '1' AND r_btn_r_prev = '0') then 
                
                v_jumbled_lfsr := r_lfsr_3bit xor std_logic_vector(r_seed_counter(10 downto 8));
                if (v_jumbled_lfsr /= "000") then
                    r_lfsr_3bit <= v_jumbled_lfsr;
                end if;
            end if;

            -- Auto-pause logic
            if (r_game_state /= s_WAIT_FOR_START and
                r_game_state /= s_GAME_PAUSED and
                r_game_state /= s_GAME_OVER) then
                
                if (r_my_pause = '1' AND (i_sw_single_player = '1' OR i_other_pause = '1')) then
                    r_game_state <= s_GAME_PAUSED;
                end if;
            end if;
            
            -- Hard drop search (runs every clock)
            if (r_game_state = s_GAME_HARD_DROP_SEARCH) then
                if can_move4(r_occ_board, r_square_x, r_square_y, r_falling_shape, r_rotation_state, 0, +1) then
                    r_square_y <= r_square_y + 1;
                    r_frame_y  <= r_square_y + 1;
                    r_frame_x  <= r_square_x;
                else
                    -- Lock piece
                    for i in 0 to 3 loop
                        r_game_board(r_square_y + block_off_y(r_falling_shape, r_rotation_state, i))
                                     (r_square_x + block_off_x(r_falling_shape, r_rotation_state, i)) <= shape_to_cell(r_falling_shape);
                        r_occ_board (r_square_y + block_off_y(r_falling_shape, r_rotation_state, i))
                                     (r_square_x + block_off_x(r_falling_shape, r_rotation_state, i)) <= '1';
                    end loop;
                    r_check_y_row    <= C_BOARD_H-1;
                    r_check_x_counter<= 0;
                    r_line_is_full   <= '1';
                    r_game_state     <= s_GAME_CHECK_LINE;
                    w_start_display_send<= '1';
                    r_lines_cleared_this_turn <= 0;
                end if;
                
            elsif (i_display_busy = '0' AND w_start_display_send = '0') then
                
                case r_game_state is
                
                    when s_WAIT_FOR_START =>
                        if (r_my_ready = '1' AND (i_sw_single_player = '1' OR i_other_ready = '1')) then
                            r_game_state <= s_GAME_RESPAWN;
                            w_start_display_send <= '1';
                        end if;
                    
                    when s_GAME_PAUSED =>
                        if (r_my_pause = '0' AND (i_sw_single_player = '1' OR i_other_pause = '0')) then
                            r_game_state <= s_GAME_FALLING;
                        elsif (r_my_ready = '1' AND (i_sw_single_player = '1' OR i_other_ready = '1')) then
                            r_game_board <= (others => (others => C_CELL_EMPTY));
                            r_occ_board  <= (others => (others => '0'));
                            r_score      <= 0;
                            v_next_my_pause := '0';
                            r_game_state <= s_WAIT_FOR_START;
                            w_start_display_send <= '1';
                            r_garbage_to_add_count <= 0;
                        end if;
                        
                    when s_GAME_FALLING =>
                        if (i_buttons(5) = '1' AND r_btn_l_prev = '0') then 
                            if can_move4(r_occ_board, r_square_x, r_square_y, r_falling_shape, r_rotation_state, -1, 0) then
                                r_square_x <= r_square_x - 1;
                                r_frame_x  <= r_square_x - 1;
                                r_frame_y  <= r_square_y;
                                w_start_display_send <= '1';
                            end if;
                            
                        elsif (i_buttons(4) = '1' AND r_btn_r_prev = '0') then 
                            if can_move4(r_occ_board, r_square_x, r_square_y, r_falling_shape, r_rotation_state, +1, 0) then
                                r_square_x <= r_square_x + 1;
                                r_frame_x  <= r_square_x + 1;
                                r_frame_y  <= r_square_y;
                                w_start_display_send <= '1';
                            end if;
                            
                        elsif (w_rotate_pulse = '1') then
                            v_next_rot := (r_rotation_state + 1) mod 4;
                            -- Wall kick system
                            if can_move4(r_occ_board, r_square_x, r_square_y, r_falling_shape, v_next_rot, 0, 0) then
                                r_rotation_state <= v_next_rot;
                                w_start_display_send <= '1';
                            elsif can_move4(r_occ_board, r_square_x, r_square_y, r_falling_shape, v_next_rot, -1, 0) then
                                r_rotation_state <= v_next_rot;
                                r_square_x <= r_square_x - 1;
                                r_frame_x  <= r_square_x - 1;
                                w_start_display_send <= '1';
                            elsif can_move4(r_occ_board, r_square_x, r_square_y, r_falling_shape, v_next_rot, +1, 0) then
                                r_rotation_state <= v_next_rot;
                                r_square_x <= r_square_x + 1;
                                r_frame_x  <= r_square_x + 1;
                                w_start_display_send <= '1';
                            elsif can_move4(r_occ_board, r_square_x, r_square_y, r_falling_shape, v_next_rot, -2, 0) then
                                r_rotation_state <= v_next_rot;
                                r_square_x <= r_square_x - 2;
                                r_frame_x  <= r_square_x - 2;
                                w_start_display_send <= '1';
                            elsif can_move4(r_occ_board, r_square_x, r_square_y, r_falling_shape, v_next_rot, +2, 0) then
                                r_rotation_state <= v_next_rot;
                                r_square_x <= r_square_x + 2;
                                r_frame_x  <= r_square_x + 2;
                                w_start_display_send <= '1';
                            elsif can_move4(r_occ_board, r_square_x, r_square_y, r_falling_shape, v_next_rot, -3, 0) then
                                r_rotation_state <= v_next_rot;
                                r_square_x <= r_square_x - 3;
                                r_frame_x  <= r_square_x - 3;
                                w_start_display_send <= '1';
                            end if;
                            
                        elsif (w_hard_drop_pulse = '1') then
                            r_game_state <= s_GAME_HARD_DROP_SEARCH;
                            
                        elsif (w_gravity_trigger = '1') then
                            if can_move4(r_occ_board, r_square_x, r_square_y, r_falling_shape, r_rotation_state, 0, +1) then
                                r_square_y <= r_square_y + 1;
                                r_frame_y  <= r_square_y + 1;
                                r_frame_x  <= r_square_x;
                                w_start_display_send <= '1';
                            else
                                -- Lock piece
                                for i in 0 to 3 loop
                                    r_game_board(r_square_y + block_off_y(r_falling_shape, r_rotation_state, i))
                                                 (r_square_x + block_off_x(r_falling_shape, r_rotation_state, i)) <= shape_to_cell(r_falling_shape);
                                    r_occ_board (r_square_y + block_off_y(r_falling_shape, r_rotation_state, i))
                                                 (r_square_x + block_off_x(r_falling_shape, r_rotation_state, i)) <= '1';
                                end loop;
                                r_check_y_row      <= C_BOARD_H-1;
                                r_check_x_counter  <= 0;
                                r_line_is_full     <= '1';
                                r_game_state       <= s_GAME_CHECK_LINE;
                                w_start_display_send  <= '1';
                                r_lines_cleared_this_turn <= 0;
                            end if;
                        end if;

                    when s_GAME_CHECK_LINE =>
                        if (r_check_x_counter < C_BOARD_W) then
                            if (r_occ_board(r_check_y_row)(r_check_x_counter) = '0') then
                                r_line_is_full <= '0';
                            end if;
                            r_check_x_counter <= r_check_x_counter + 1;
                        else
                            if (r_line_is_full = '1') then
                                if (r_score < 9999) then
                                    r_score <= r_score + 1;
                                end if;
                                r_lines_cleared_this_turn <= r_lines_cleared_this_turn + 1;
                                r_clear_y_counter <= r_check_y_row;
                                r_game_state      <= s_GAME_CLEAR_LINE;
                                o_sfx_trigger <= 1; -- Line clear sound
                            else
                                if (r_check_y_row = 0) then
                                    r_game_state <= s_GAME_RESPAWN;
                                else
                                    r_check_y_row     <= r_check_y_row - 1;
                                    r_check_x_counter <= 0;
                                    r_line_is_full    <= '1';
                                end if;
                            end if;
                        end if;
                        
                    when s_GAME_CLEAR_LINE =>
                        if (r_clear_y_counter > 0) then
                            r_game_board(r_clear_y_counter) <= r_game_board(r_clear_y_counter - 1);
                            r_occ_board (r_clear_y_counter) <= r_occ_board (r_clear_y_counter - 1);
                            r_clear_y_counter <= r_clear_y_counter - 1;
                        else
                            r_game_board(0) <= (others => C_CELL_EMPTY);
                            r_occ_board (0) <= (others => '0');
                            r_check_x_counter <= 0;
                            r_line_is_full    <= '1';
                            r_game_state      <= s_GAME_CHECK_LINE;
                        end if;
                        
                    when s_GAME_RESPAWN =>
                        r_my_ready <= '0';
                        -- Send garbage in 2-player mode
                        if i_sw_single_player = '0' then
                            if r_lines_cleared_this_turn >= 1 and r_lines_cleared_this_turn <= 4 then
                                o_garbage_send <= r_lines_cleared_this_turn;
                            end if;
                        end if;
                        r_lines_cleared_this_turn <= 0;
                        
                        -- Add garbage if any pending
                        if (r_garbage_to_add_count > 0 AND i_sw_single_player = '0') then
                            r_game_state <= s_GAME_ADD_GARBAGE;
                        else
                            -- Generate new piece
                            v_feedback := r_lfsr_3bit(2) xor r_lfsr_3bit(1);
                            v_next_lfsr := r_lfsr_3bit(1 downto 0) & v_feedback;
                            if (v_next_lfsr = "000") then v_next_lfsr := "101"; end if;
                            r_lfsr_3bit <= v_next_lfsr;
                            v_rand_idx := to_integer(unsigned(v_next_lfsr));

                            case (v_rand_idx - 1) is
                                when 0 => v_next_shape := s_SHAPE_I;
                                when 1 => v_next_shape := s_SHAPE_O;
                                when 2 => v_next_shape := s_SHAPE_S;
                                when 3 => v_next_shape := s_SHAPE_Z;
                                when 4 => v_next_shape := s_SHAPE_L;
                                when 5 => v_next_shape := s_SHAPE_J;
                                when 6 => v_next_shape := s_SHAPE_T;
                                when others => v_next_shape := s_SHAPE_I;
                            end case;

                            -- Check for game over
                            v_game_over := false;
                            case v_next_shape is
                                when s_SHAPE_I =>
                                    if (r_occ_board(0)(4)='1') or (r_occ_board(1)(4)='1') or 
                                       (r_occ_board(2)(4)='1') or (r_occ_board(3)(4)='1') then
                                        v_game_over := true;
                                    end if;
                                when s_SHAPE_O =>
                                    if (r_occ_board(0)(4)='1') or (r_occ_board(0)(5)='1') or 
                                       (r_occ_board(1)(4)='1') or (r_occ_board(1)(5)='1') then
                                        v_game_over := true;
                                    end if;
                                when s_SHAPE_S =>
                                    if (r_occ_board(0)(5)='1') or (r_occ_board(0)(6)='1') or 
                                       (r_occ_board(1)(4)='1') or (r_occ_board(1)(5)='1') then
                                        v_game_over := true;
                                    end if;
                                when s_SHAPE_Z =>
                                    if (r_occ_board(0)(4)='1') or (r_occ_board(0)(5)='1') or 
                                       (r_occ_board(1)(5)='1') or (r_occ_board(1)(6)='1') then
                                        v_game_over := true;
                                    end if;
                                when s_SHAPE_L =>
                                    if (r_occ_board(0)(4)='1') or (r_occ_board(1)(4)='1') or 
                                       (r_occ_board(2)(4)='1') or (r_occ_board(2)(5)='1') then
                                        v_game_over := true;
                                    end if;
                                when s_SHAPE_J =>
                                    if (r_occ_board(0)(5)='1') or (r_occ_board(1)(5)='1') or 
                                       (r_occ_board(2)(5)='1') or (r_occ_board(2)(4)='1') then
                                        v_game_over := true;
                                    end if;
                                when s_SHAPE_T =>
                                    if (r_occ_board(0)(4)='1') or (r_occ_board(0)(5)='1') or 
                                       (r_occ_board(0)(6)='1') or (r_occ_board(1)(5)='1') then
                                        v_game_over := true;
                                    end if;
                            end case;

                            if v_game_over then
                                r_game_state      <= s_GAME_OVER;
                                w_start_display_send <= '1';
                                r_game_over_blink_counter <= 0;
                                r_game_over_blink_state <= '0';
                                v_next_my_pause := '1';
                                o_sfx_trigger <= 2; -- Game over sound
                            else
                                r_square_y       <= 0;
                                r_frame_y        <= 0;
                                r_square_x       <= 4;
                                r_frame_x        <= 4;
                                r_rotation_state <= 0;
                                r_falling_shape  <= v_next_shape;
                                w_start_display_send<= '1';
                                r_game_state     <= s_GAME_FALLING;
                            end if;
                        end if;
                        
                    when s_GAME_ADD_GARBAGE =>
                        v_hole_x := to_integer(unsigned(r_seed_counter(3 downto 0))) mod C_BOARD_W;
                        -- Create garbage line with hole
                        for x in 0 to C_BOARD_W-1 loop
                            if x = v_hole_x then
                                v_garbage_line(x) := C_CELL_EMPTY;
                                v_garbage_occ(x)  := '0';
                            else
                                v_garbage_line(x) := C_CELL_T;
                                v_garbage_occ(x)  := '1';
                            end if;
                        end loop;
                        
                        -- Check for game over
                        if (r_occ_board(0) /= (others => '0')) then
                            r_game_state    <= s_GAME_OVER;
                            v_next_my_pause := '1';
                            r_garbage_to_add_count <= 0;
                            o_sfx_trigger <= 2;
                        else
                            -- Shift board up
                            for y in 0 to C_BOARD_H-2 loop
                                r_game_board(y) <= r_game_board(y+1);
                                r_occ_board(y)  <= r_occ_board(y+1);
                            end loop;
                            
                            -- Add garbage at bottom
                            r_game_board(C_BOARD_H-1) <= v_garbage_line;
                            r_occ_board(C_BOARD_H-1)  <= v_garbage_occ;
                            
                            if (r_garbage_to_add_count > 1) then
                                r_garbage_to_add_count <= r_garbage_to_add_count - 1;
                            else
                                r_garbage_to_add_count <= 0;
                                r_game_state <= s_GAME_RESPAWN;
                            end if;
                            w_start_display_send <= '1';
                        end if;
                        
                    when s_GAME_OVER =>
                        if (r_my_ready = '1' AND (i_sw_single_player = '1' OR i_other_ready = '1')) then
                            r_game_board <= (others => (others => C_CELL_EMPTY));
                            r_occ_board  <= (others => (others => '0'));
                            r_score      <= 0;
                            v_next_my_pause := '0';
                            r_game_state <= s_WAIT_FOR_START;
                            w_start_display_send <= '1';
                            r_garbage_to_add_count <= 0;
                        elsif (i_display_busy = '0' AND w_start_display_send = '0') then
                            if (r_game_over_blink_counter < C_BLINK_TIMER_MAX) then
                                r_game_over_blink_counter <= r_game_over_blink_counter + 1;
                            else
                                r_game_over_blink_counter <= 0;
                                r_game_over_blink_state <= not r_game_over_blink_state;
                                w_start_display_send <= '1';
                            end if;
                        end if;
                        
                    when s_GAME_HARD_DROP_SEARCH =>
                        null;
                        
                end case;
            end if;
            
            r_my_pause <= v_next_my_pause;
            
        end if;
    end process;
    
end Behavioral;