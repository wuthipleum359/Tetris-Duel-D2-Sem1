library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.tetris_types_pkg.all;

-- =====================================================================
-- Module: Tetris Audio Controller
-- Description: Manages background music (BGM) and sound effects (SFX)
--              Plays Tetris theme and game event sounds
-- =====================================================================
entity tetris_audio_controller is
    Generic (
        G_CLK_FREQ : integer := 20_000_000
    );
    Port (
        i_clk         : in  STD_LOGIC;
        i_rst         : in  STD_LOGIC;
        
        i_sw_music    : in  STD_LOGIC;  -- Enable background music
        i_game_state  : in  T_GAME_FSM;
        i_sfx_trigger : in  integer range 0 to 2;  -- 0=none, 1=line_clear, 2=game_over
        i_uart_busy   : in  STD_LOGIC;  -- Pause music during UART transmission
        
        o_buzzer_out  : out STD_LOGIC
    );
end tetris_audio_controller;

architecture Behavioral of tetris_audio_controller is
    
    constant C_NOTE_REST : integer := 0;
    constant C_NOTE_E5   : integer := 15168;
    constant C_NOTE_B4   : integer := 20242;
    constant C_NOTE_C5   : integer := 19111;
    constant C_NOTE_D5   : integer := 17025;
    constant C_NOTE_A4   : integer := 22727;
    constant C_NOTE_F5   : integer := 14317;
    constant C_NOTE_A5   : integer := 11363;
    constant C_NOTE_G5S  : integer := 12038;
    
    constant C_NOTE_DURATION_BASE : integer := 4_000_000;
    constant C_DUR_QUARTER        : integer := 2;
    constant C_DUR_EIGHTH         : integer := 1;
    
    type T_NOTE is record
        period   : integer;
        duration : integer;
    end record;
    
    type T_SONG_ROM is array (0 to 39) of T_NOTE;
    
    constant C_SONG_ROM : T_SONG_ROM := (
        (period => C_NOTE_E5,   duration => C_DUR_QUARTER),  -- 0
        (period => C_NOTE_B4,   duration => C_DUR_EIGHTH),   -- 1
        (period => C_NOTE_C5,   duration => C_DUR_EIGHTH),   -- 2
        (period => C_NOTE_D5,   duration => C_DUR_QUARTER),  -- 3
        (period => C_NOTE_C5,   duration => C_DUR_EIGHTH),   -- 4
        (period => C_NOTE_B4,   duration => C_DUR_EIGHTH),   -- 5
        (period => C_NOTE_A4,   duration => C_DUR_QUARTER),  -- 6
        (period => C_NOTE_A4,   duration => C_DUR_EIGHTH),   -- 7
        (period => C_NOTE_C5,   duration => C_DUR_EIGHTH),   -- 8
        (period => C_NOTE_E5,   duration => C_DUR_QUARTER),  -- 9
        (period => C_NOTE_D5,   duration => C_DUR_EIGHTH),   -- 10
        (period => C_NOTE_C5,   duration => C_DUR_EIGHTH),   -- 11
        (period => C_NOTE_B4,   duration => C_DUR_QUARTER),  -- 12
        (period => C_NOTE_B4,   duration => C_DUR_EIGHTH),   -- 13
        (period => C_NOTE_C5,   duration => C_DUR_EIGHTH),   -- 14
        (period => C_NOTE_D5,   duration => C_DUR_QUARTER),  -- 15
        (period => C_NOTE_E5,   duration => C_DUR_QUARTER),  -- 16
        (period => C_NOTE_C5,   duration => C_DUR_QUARTER),  -- 17
        (period => C_NOTE_A4,   duration => C_DUR_QUARTER),  -- 18
        (period => C_NOTE_A4,   duration => C_DUR_EIGHTH),   -- 19
        (period => C_NOTE_REST, duration => C_DUR_EIGHTH),   -- 20
        (period => C_NOTE_D5,   duration => C_DUR_QUARTER),  -- 21
        (period => C_NOTE_F5,   duration => C_DUR_EIGHTH),   -- 22
        (period => C_NOTE_A5,   duration => C_DUR_QUARTER),  -- 23
        (period => C_NOTE_G5S,  duration => C_DUR_EIGHTH),   -- 24
        (period => C_NOTE_F5,   duration => C_DUR_EIGHTH),   -- 25
        (period => C_NOTE_E5,   duration => C_DUR_QUARTER),  -- 26
        (period => C_NOTE_C5,   duration => C_DUR_EIGHTH),   -- 27
        (period => C_NOTE_E5,   duration => C_DUR_QUARTER),  -- 28
        (period => C_NOTE_D5,   duration => C_DUR_EIGHTH),   -- 29
        (period => C_NOTE_C5,   duration => C_DUR_EIGHTH),   -- 30
        (period => C_NOTE_B4,   duration => C_DUR_QUARTER),  -- 31
        (period => C_NOTE_B4,   duration => C_DUR_EIGHTH),   -- 32
        (period => C_NOTE_C5,   duration => C_DUR_EIGHTH),   -- 33
        (period => C_NOTE_D5,   duration => C_DUR_QUARTER),  -- 34
        (period => C_NOTE_E5,   duration => C_DUR_QUARTER),  -- 35
        (period => C_NOTE_C5,   duration => C_DUR_QUARTER),  -- 36
        (period => C_NOTE_A4,   duration => C_DUR_QUARTER),  -- 37
        (period => C_NOTE_A4,   duration => C_DUR_QUARTER),  -- 38
        (period => C_NOTE_REST, duration => C_DUR_QUARTER)   -- 39
    );
    
    constant C_SFX_LINE_CLEAR_PERIOD : integer := C_NOTE_A5;
    constant C_SFX_GAME_OVER_PERIOD  : integer := C_NOTE_A4;
    constant C_SFX_LINE_CLEAR_DUR    : integer := 6_000_000;
    constant C_SFX_GAME_OVER_DUR     : integer := 24_000_000;
    
    type T_MUSIC_FSM is (s_MUSIC_READ_NOTE, s_MUSIC_PLAYING);
    signal r_music_state : T_MUSIC_FSM := s_MUSIC_READ_NOTE;
    
    signal r_song_idx             : integer range 0 to C_SONG_ROM'length-1 := 0;
    signal r_note_duration_cnt    : integer := 0;
    signal r_note_freq_cnt        : integer := 0;
    signal r_current_note_period  : integer := 0;
    signal r_current_note_dur     : integer := 0;
    signal w_buzzer_toggle        : std_logic := '0';
    
    signal r_sfx_period       : integer := C_NOTE_REST;
    signal r_sfx_duration_cnt : integer := 0;
    
    signal w_final_buzzer_period : integer := C_NOTE_REST;
    
begin
    
    -- =====================================================================
    -- MUSIC FSM PROCESS (Background Music)
    -- =====================================================================
    MUSIC_FSM_PROCESS : process(i_clk)
    begin
        if rising_edge(i_clk) then
            if i_rst = '1' or i_sw_music = '0' then
                r_current_note_period <= C_NOTE_REST;
                r_music_state <= s_MUSIC_READ_NOTE;
                r_song_idx <= 0;
                r_note_duration_cnt <= 0;
            else 
                -- Only play music during active gameplay
                if i_game_state /= s_GAME_OVER AND
                   i_game_state /= s_WAIT_FOR_START AND
                   i_game_state /= s_GAME_PAUSED then
                    
                    case r_music_state is
                        when s_MUSIC_READ_NOTE =>
                            r_current_note_period <= C_SONG_ROM(r_song_idx).period;
                            r_current_note_dur    <= C_SONG_ROM(r_song_idx).duration * C_NOTE_DURATION_BASE;
                            r_note_duration_cnt <= 0;
                            r_music_state <= s_MUSIC_PLAYING;
                            
                        when s_MUSIC_PLAYING =>
                            -- Pause music during UART transmission to avoid audio glitches
                            if (i_game_state /= s_GAME_PAUSED AND i_uart_busy = '0') then
                                if r_note_duration_cnt < r_current_note_dur then
                                    r_note_duration_cnt <= r_note_duration_cnt + 1;
                                else
                                    -- Move to next note
                                    if r_song_idx = C_SONG_ROM'length-1 then
                                        r_song_idx <= 0;  
                                    else
                                        r_song_idx <= r_song_idx + 1;
                                    end if;
                                    r_music_state <= s_MUSIC_READ_NOTE;
                                end if;
                            end if;
                    end case;
                else 
                    -- Reset music when not playing
                    r_current_note_period <= C_NOTE_REST;
                    r_music_state <= s_MUSIC_READ_NOTE;
                    r_song_idx <= 0; 
                end if;
            end if;
        end if;
    end process;
    
    -- =====================================================================
    -- SFX PLAYER PROCESS (Sound Effects)
    -- =====================================================================
    SFX_PLAYER_PROCESS : process(i_clk)
    begin
        if rising_edge(i_clk) then
            if i_rst = '1' then
                r_sfx_period <= C_NOTE_REST;
                r_sfx_duration_cnt <= 0;
            else
                -- Start new sound effect if triggered and no SFX is playing
                if i_sfx_trigger > 0 and r_sfx_duration_cnt = 0 then
                    if i_sfx_trigger = 1 then -- Line Clear
                        r_sfx_period <= C_SFX_LINE_CLEAR_PERIOD;
                        r_sfx_duration_cnt <= C_SFX_LINE_CLEAR_DUR;
                    elsif i_sfx_trigger = 2 then -- Game Over
                        r_sfx_period <= C_SFX_GAME_OVER_PERIOD;
                        r_sfx_duration_cnt <= C_SFX_GAME_OVER_DUR;
                    end if;
    
                -- Count down SFX duration
                elsif r_sfx_duration_cnt > 0 then
                    if (i_game_state /= s_GAME_PAUSED AND i_uart_busy = '0') then
                        r_sfx_duration_cnt <= r_sfx_duration_cnt - 1;
                    end if;
                    if r_sfx_duration_cnt = 1 then
                       r_sfx_period <= C_NOTE_REST;
                    end if;
                else
                    r_sfx_period <= C_NOTE_REST;
                end if;
            end if;
        end if;
    end process;
    
    -- =====================================================================
    -- AUDIO MUX (SFX has priority over BGM)
    -- =====================================================================
    w_final_buzzer_period <= r_sfx_period when r_sfx_period /= C_NOTE_REST else
                             r_current_note_period;
    
    -- =====================================================================
    -- BUZZER FREQUENCY GENERATOR
    -- =====================================================================
    BUZZER_FREQ_GEN_PROCESS : process(i_clk)
    begin
        if rising_edge(i_clk) then
            if i_rst = '1' then
                r_note_freq_cnt <= 0;
                w_buzzer_toggle <= '0';
            elsif w_final_buzzer_period = C_NOTE_REST then 
                r_note_freq_cnt <= 0;
                w_buzzer_toggle <= '0';
            else
                if r_note_freq_cnt < w_final_buzzer_period then 
                    r_note_freq_cnt <= r_note_freq_cnt + 1;
                else
                    r_note_freq_cnt <= 0;
                    w_buzzer_toggle <= not w_buzzer_toggle;
                end if;
            end if;
        end if;
    end process;
    
    o_buzzer_out <= w_buzzer_toggle;
    
end Behavioral;
