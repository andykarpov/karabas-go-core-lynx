-- GHDL testbench of lynx_machine: loads a cartridge / BS93 file the way the board
-- loader does (16-bit words, byte address, reset held), serves rom_req from the
-- file, collects the pixel stream into frames (PPM files) and logs the audio range.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity tb_lynx is
   generic
   (
      CART    : string  := "tests/bars.o";
      OUTP    : string  := "build/frame";
      FRAMES  : integer := 3;
      BIOS    : string  := ""                  -- optional boot ROM file (512 bytes)
   );
end entity;

architecture sim of tb_lynx is

   constant MAXROM : integer := 1048576;
   type t_mem is array(0 to MAXROM - 1) of std_logic_vector(7 downto 0);
   type t_char_file is file of character;

   signal clk           : std_logic := '0';
   signal reset         : std_logic := '1';
   signal rom_addr      : std_logic_vector(19 downto 0);
   signal rom_byte      : std_logic_vector(7 downto 0) := (others => '0');
   signal rom_req       : std_logic;
   signal rom_ack       : std_logic := '0';
   signal romsize       : std_logic_vector(19 downto 0) := (others => '0');
   signal romwrite_data : std_logic_vector(15 downto 0) := (others => '0');
   signal romwrite_addr : std_logic_vector(19 downto 0) := (others => '0');
   signal romwrite_wren : std_logic := '0';
   signal bios_wraddr   : std_logic_vector(8 downto 0) := (others => '0');
   signal bios_wrdata   : std_logic_vector(7 downto 0) := (others => '0');
   signal bios_wr       : std_logic := '0';
   signal pixel_addr_v  : std_logic_vector(13 downto 0);
   signal pixel_addr    : integer range 0 to 16383;
   signal pixel_data    : std_logic_vector(11 downto 0);
   signal pixel_we      : std_logic;
   signal audio_l       : std_logic_vector(15 downto 0);
   signal audio_r       : std_logic_vector(15 downto 0);
   signal done          : boolean := false;

   shared variable rom  : t_mem;
   shared variable rom_len : integer := 0;

   procedure load_file(name : string; len : out integer) is
      file f : t_char_file;
      variable c : character;
      variable n : integer := 0;
   begin
      file_open(f, name, read_mode);
      while not endfile(f) and n < MAXROM loop
         read(f, c);
         rom(n) := std_logic_vector(to_unsigned(character'pos(c), 8));
         n := n + 1;
      end loop;
      file_close(f);
      len := n;
   end procedure;

begin

   clk <= not clk after 7.8125 ns when not done else '0';   -- 64 MHz

   idut : entity work.lynx_machine
   port map
   (
      clk => clk, reset => reset, pause => '0',
      rom_addr => rom_addr, rom_byte => rom_byte, rom_req => rom_req, rom_ack => rom_ack,
      romsize => romsize, romwrite_data => romwrite_data, romwrite_addr => romwrite_addr, romwrite_wren => romwrite_wren,
      bios_wraddr => bios_wraddr, bios_wrdata => bios_wrdata, bios_wr => bios_wr,
      pixel_addr => pixel_addr_v, pixel_data => pixel_data, pixel_we => pixel_we,
      audio_l => audio_l, audio_r => audio_r,
      joy_up => '0', joy_down => '0', joy_left => '0', joy_right => '0',
      key_a => '0', key_b => '0', option1 => '0', option2 => '0', key_pause => '0'
   );

   pixel_addr <= to_integer(unsigned(pixel_addr_v));

   -- loader: the boot ROM (optional), then the file as 16-bit words, one every 4 clocks
   process
      variable n : integer;
      variable bios_len : integer;
      variable bios_mem : t_mem;
   begin
      reset <= '1';
      if BIOS'length > 0 then
         load_file(BIOS, bios_len);
         for i in 0 to 511 loop
            bios_mem(i) := rom(i);
         end loop;
         for i in 0 to 511 loop
            wait until rising_edge(clk);
            bios_wraddr <= std_logic_vector(to_unsigned(i, 9));
            bios_wrdata <= bios_mem(i);
            bios_wr     <= '1';
            wait until rising_edge(clk);
            bios_wr     <= '0';
         end loop;
      end if;
      load_file(CART, n);
      rom_len := n;
      report "cart " & CART & ": " & integer'image(n) & " bytes";
      for i in 0 to (n + 1) / 2 - 1 loop
         wait until rising_edge(clk);
         romwrite_addr <= std_logic_vector(to_unsigned(i * 2, 20));
         romwrite_data <= rom(i * 2 + 1) & rom(i * 2);
         romwrite_wren <= '1';
         romsize       <= std_logic_vector(to_unsigned(i * 2, 20));
         wait until rising_edge(clk);
         romwrite_wren <= '0';
         wait until rising_edge(clk);
         wait until rising_edge(clk);
      end loop;
      for i in 0 to 15 loop
         wait until rising_edge(clk);
      end loop;
      reset <= '0';
      wait;
   end process;

   -- cartridge ROM: the byte 2 clocks after the request
   process (clk)
      variable pend : integer := 0;
      variable a    : integer;
   begin
      if rising_edge(clk) then
         rom_ack <= '0';
         if rom_req = '1' then
            pend := 2;
            a    := to_integer(unsigned(rom_addr));
         elsif pend > 0 then
            pend := pend - 1;
            if pend = 0 then
               rom_byte <= rom(a);
               rom_ack  <= '1';
            end if;
         end if;
      end if;
   end process;

   -- frames: PPM per frame, written when the last pixel arrives; audio range per frame
   process
      type t_fb is array(0 to 16319) of std_logic_vector(11 downto 0);
      variable fb    : t_fb := (others => (others => '0'));
      variable frame : integer := 0;
      variable amin, amax : integer := 0;
      variable a     : integer;
      variable l     : line;
      file     f     : text;
      variable cycles : integer := 0;
   begin
      wait until rising_edge(clk);
      cycles := cycles + 1;
      if reset = '0' then
         a := to_integer(signed(audio_l));
         if a < amin then amin := a; end if;
         if a > amax then amax := a; end if;
      end if;
      if pixel_we = '1' then
         fb(pixel_addr) := pixel_data;
         if pixel_addr = 16319 then
            file_open(f, OUTP & integer'image(frame) & ".ppm", write_mode);
            write(l, string'("P3 160 102 15")); writeline(f, l);
            for y in 0 to 101 loop
               for x in 0 to 159 loop
                  -- pixel_data = R(11:8) G(7:4) B(3:0), as the MiSTer top reads it
                  write(l, integer'image(to_integer(unsigned(fb(y * 160 + x)(11 downto 8)))) & " " &
                           integer'image(to_integer(unsigned(fb(y * 160 + x)(7 downto 4)))) & " " &
                           integer'image(to_integer(unsigned(fb(y * 160 + x)(3 downto 0)))) & " ");
               end loop;
               writeline(f, l);
            end loop;
            file_close(f);
            report "frame " & integer'image(frame) & " at clk " & integer'image(cycles) &
                   ", audio " & integer'image(amin) & " .. " & integer'image(amax);
            amin := 0; amax := 0;
            frame := frame + 1;
            if frame = FRAMES then
               done <= true;
               wait;
            end if;
         end if;
      end if;
   end process;

end architecture;
