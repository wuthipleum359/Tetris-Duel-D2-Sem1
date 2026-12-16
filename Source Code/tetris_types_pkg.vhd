library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- =====================================================================
-- Package: Tetris Game Types and Constants
-- Description: Shared types, constants, and functions for Tetris game
-- =====================================================================
package tetris_types_pkg is
    
    -- Board dimensions
    constant C_BOARD_W : integer := 10;
    constant C_BOARD_H : integer := 20;
    
    -- Cell types
    subtype T_CELL is std_logic_vector(2 downto 0);
    constant C_CELL_EMPTY : T_CELL := "000";
    constant C_CELL_I     : T_CELL := "001";
    constant C_CELL_O     : T_CELL := "010";
    constant C_CELL_S     : T_CELL := "011";
    constant C_CELL_Z     : T_CELL := "100";
    constant C_CELL_L     : T_CELL := "101";
    constant C_CELL_J     : T_CELL := "110";
    constant C_CELL_T     : T_CELL := "111";
    
    -- Shape enumeration
    type T_SHAPE is (s_SHAPE_I, s_SHAPE_O, s_SHAPE_S, s_SHAPE_Z, s_SHAPE_L, s_SHAPE_J, s_SHAPE_T);
    
    -- Board memory types
    type T_RAM_ROW  is array (0 to C_BOARD_W-1) of T_CELL;
    type T_RAM_Type is array (0 to C_BOARD_H-1) of T_RAM_ROW;
    type T_OCC_ROW  is array (0 to C_BOARD_W-1) of std_logic;
    type T_OCC_Type is array (0 to C_BOARD_H-1) of T_OCC_ROW;
    
    -- Game FSM states
    type T_GAME_FSM is (
        s_WAIT_FOR_START, 
        s_GAME_PAUSED, 
        s_GAME_FALLING, 
        s_GAME_CHECK_LINE, 
        s_GAME_CLEAR_LINE,
        s_GAME_RESPAWN, 
        s_GAME_ADD_GARBAGE, 
        s_GAME_HARD_DROP_SEARCH, 
        s_GAME_OVER
    );
    
    -- Function declarations
    function shape_to_cell(s : T_SHAPE) return T_CELL;
    function block_off_x(shape : T_SHAPE; rot : integer; idx : integer) return integer;
    function block_off_y(shape : T_SHAPE; rot : integer; idx : integer) return integer;
    function can_move4(occ : T_OCC_Type; px, py: integer; shape : T_SHAPE; rot : integer; dx, dy: integer) return boolean;
    function piece_covers(ax, ay : integer; px, py : integer; shape : T_SHAPE; rot : integer) return boolean;
    
end package tetris_types_pkg;

package body tetris_types_pkg is
    
    function shape_to_cell(s : T_SHAPE) return T_CELL is
    begin
        case s is
            when s_SHAPE_I => return C_CELL_I;
            when s_SHAPE_O => return C_CELL_O;
            when s_SHAPE_S => return C_CELL_S;
            when s_SHAPE_Z => return C_CELL_Z;
            when s_SHAPE_L => return C_CELL_L;
            when s_SHAPE_J => return C_CELL_J;
            when s_SHAPE_T => return C_CELL_T;
        end case;
    end function;
    
    function block_off_x(shape : T_SHAPE; rot : integer; idx : integer) return integer is
    begin
        case shape is
            when s_SHAPE_I =>
                if (rot = 1) or (rot = 3) then
                    case idx is
                        when 0 => return 0;
                        when 1 => return 1;
                        when 2 => return 2;
                        when others => return 3;
                    end case;
                else
                    return 0;
                end if;
                
            when s_SHAPE_O =>
                case idx is
                    when 0 => return 0;
                    when 1 => return 1;
                    when 2 => return 0;
                    when others => return 1;
                end case;
                
            when s_SHAPE_S =>
                if (rot = 1) or (rot = 3) then
                    case idx is
                        when 0 => return 0;
                        when 1 => return 0;
                        when 2 => return 1;
                        when others => return 1;
                    end case;
                else
                    case idx is
                        when 0 => return 1;
                        when 1 => return 2;
                        when 2 => return 0;
                        when others => return 1;
                    end case;
                end if;
                
            when s_SHAPE_Z =>
                if (rot = 1) or (rot = 3) then
                    case idx is
                        when 0 => return 1;
                        when 1 => return 0;
                        when 2 => return 1;
                        when others => return 0;
                    end case;
                else
                    case idx is
                        when 0 => return 0;
                        when 1 => return 1;
                        when 2 => return 1;
                        when others => return 2;
                    end case;
                end if;
                
            when s_SHAPE_L =>
                case rot is
                    when 0 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 0;
                            when 2 => return 0;
                            when others => return 1;
                        end case;
                    when 1 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 1;
                            when 2 => return 2;
                            when others => return 0;
                        end case;
                    when 2 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 1;
                            when 2 => return 1;
                            when others => return 1;
                        end case;
                    when others =>
                        case idx is
                            when 0 => return 2;
                            when 1 => return 0;
                            when 2 => return 1;
                            when others => return 2;
                        end case;
                end case;
                
            when s_SHAPE_J =>
                case rot is
                    when 0 =>
                        case idx is
                            when 0 => return 1;
                            when 1 => return 1;
                            when 2 => return 1;
                            when others => return 0;
                        end case;
                    when 1 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 0;
                            when 2 => return 1;
                            when others => return 2;
                        end case;
                    when 2 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 0;
                            when 2 => return 0;
                            when others => return 1;
                        end case;
                    when others =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 1;
                            when 2 => return 2;
                            when others => return 2;
                        end case;
                end case;
                
            when s_SHAPE_T =>
                case rot is
                    when 0 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 1;
                            when 2 => return 2;
                            when others => return 1;
                        end case;
                    when 1 =>
                        case idx is
                            when 0 => return 1;
                            when 1 => return 0;
                            when 2 => return 1;
                            when others => return 1;
                        end case;
                    when 2 =>
                        case idx is
                            when 0 => return 1;
                            when 1 => return 0;
                            when 2 => return 1;
                            when others => return 2;
                        end case;
                    when others =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 0;
                            when 2 => return 1;
                            when others => return 0;
                        end case;
                end case;
        end case;
    end function;
    
    function block_off_y(shape : T_SHAPE; rot : integer; idx : integer) return integer is
    begin
        case shape is
            when s_SHAPE_I =>
                if (rot = 1) or (rot = 3) then
                    return 0;
                else
                    case idx is
                        when 0 => return 0;
                        when 1 => return 1;
                        when 2 => return 2;
                        when others => return 3;
                    end case;
                end if;
                
            when s_SHAPE_O =>
                case idx is
                    when 0 => return 0;
                    when 1 => return 0;
                    when 2 => return 1;
                    when others => return 1;
                end case;
                
            when s_SHAPE_S =>
                if (rot = 1) or (rot = 3) then
                    case idx is
                        when 0 => return 0;
                        when 1 => return 1;
                        when 2 => return 1;
                        when others => return 2;
                    end case;
                else
                    case idx is
                        when 0 => return 0;
                        when 1 => return 0;
                        when 2 => return 1;
                        when others => return 1;
                    end case;
                end if;
                
            when s_SHAPE_Z =>
                if (rot = 1) or (rot = 3) then
                    case idx is
                        when 0 => return 0;
                        when 1 => return 1;
                        when 2 => return 1;
                        when others => return 2;
                    end case;
                else
                    case idx is
                        when 0 => return 0;
                        when 1 => return 0;
                        when 2 => return 1;
                        when others => return 1;
                    end case;
                end if;
                
            when s_SHAPE_L =>
                case rot is
                    when 0 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 1;
                            when 2 => return 2;
                            when others => return 2;
                        end case;
                    when 1 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 0;
                            when 2 => return 0;
                            when others => return 1;
                        end case;
                    when 2 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 0;
                            when 2 => return 1;
                            when others => return 2;
                        end case;
                    when others =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 1;
                            when 2 => return 1;
                            when others => return 1;
                        end case;
                end case;
                
            when s_SHAPE_J =>
                case rot is
                    when 0 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 1;
                            when 2 => return 2;
                            when others => return 2;
                        end case;
                    when 1 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 1;
                            when 2 => return 1;
                            when others => return 1;
                        end case;
                    when 2 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 1;
                            when 2 => return 2;
                            when others => return 0;
                        end case;
                    when others =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 0;
                            when 2 => return 0;
                            when others => return 1;
                        end case;
                end case;
                
            when s_SHAPE_T =>
                case rot is
                    when 0 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 0;
                            when 2 => return 0;
                            when others => return 1;
                        end case;
                    when 1 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 1;
                            when 2 => return 1;
                            when others => return 2;
                        end case;
                    when 2 =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 1;
                            when 2 => return 1;
                            when others => return 1;
                        end case;
                    when others =>
                        case idx is
                            when 0 => return 0;
                            when 1 => return 1;
                            when 2 => return 1;
                            when others => return 2;
                        end case;
                end case;
        end case;
    end function;
    
    function can_move4(
        occ   : T_OCC_Type;
        px, py: integer;
        shape : T_SHAPE;
        rot   : integer;
        dx, dy: integer
    ) return boolean is
        variable ok : boolean := true;
        variable nx, ny : integer;
    begin
        for i in 0 to 3 loop
            nx := px + block_off_x(shape, rot, i) + dx;
            ny := py + block_off_y(shape, rot, i) + dy;
            
            if (nx < 0) or (nx >= C_BOARD_W) or (ny < 0) or (ny >= C_BOARD_H) then
                ok := false;
            elsif occ(ny)(nx) = '1' then
                ok := false;
            end if;
        end loop;
        
        return ok;
    end function;
    
    function piece_covers(
        ax, ay : integer;
        px, py : integer;
        shape  : T_SHAPE;
        rot    : integer
    ) return boolean is
    begin
        for i in 0 to 3 loop
            if (ax = px + block_off_x(shape, rot, i)) and 
               (ay = py + block_off_y(shape, rot, i)) then
                return true;
            end if;
        end loop;
        return false;
    end function;
    
end package body tetris_types_pkg;
