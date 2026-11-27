-- The Lynx machine of the karabas core: LynxTop of AtariLynx_MiSTer with the
-- features left out of v1 tied off (savestates, rewind, cheats, fps overlay,
-- turbo, fast forward, ComLynx). The frame buffer, the cartridge memory and
-- the boot ROM loading are in the board top.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity lynx_machine is
   port
   (
      clk            : in  std_logic;                      -- 64 MHz, the machine makes its own ce = 1/4
      reset          : in  std_logic;
      pause          : in  std_logic;

      -- cartridge ROM (SDRAM): one byte per request, rom_ack when rom_byte is valid
      rom_addr       : out std_logic_vector(19 downto 0);
      rom_byte       : in  std_logic_vector(7 downto 0);
      rom_req        : out std_logic;
      rom_ack        : in  std_logic;

      -- the loading of the cartridge file: the machine reads the header (LYNX / BS93) and
      -- copies a BS93 program into its RAM; romsize = last byte address of the file
      romsize        : in  std_logic_vector(19 downto 0);
      romwrite_data  : in  std_logic_vector(15 downto 0);
      romwrite_addr  : in  std_logic_vector(19 downto 0);
      romwrite_wren  : in  std_logic;

      -- boot ROM (512 bytes, the user's file)
      bios_wraddr    : in  std_logic_vector(8 downto 0);
      bios_wrdata    : in  std_logic_vector(7 downto 0);
      bios_wr        : in  std_logic;

      -- video: 160 x 102 pixels, RGB444, address = y * 160 + x
      pixel_addr     : out std_logic_vector(13 downto 0);
      pixel_data     : out std_logic_vector(11 downto 0);
      pixel_we       : out std_logic;

      audio_l        : out std_logic_vector(15 downto 0);  -- signed
      audio_r        : out std_logic_vector(15 downto 0);

      -- buttons, 1 = pressed
      joy_up         : in  std_logic;
      joy_down       : in  std_logic;
      joy_left       : in  std_logic;
      joy_right      : in  std_logic;
      key_a          : in  std_logic;
      key_b          : in  std_logic;
      option1        : in  std_logic;
      option2        : in  std_logic;
      key_pause      : in  std_logic
   );
end entity;

architecture arch of lynx_machine is
   signal pixel_addr_i : integer range 0 to 16319;
begin

   pixel_addr <= std_logic_vector(to_unsigned(pixel_addr_i, 14));

   ilynx : entity work.LynxTop
   port map
   (
      clk                   => clk,
      reset_in              => reset,
      pause_in              => pause,

      rom_addr              => rom_addr,
      rom_byte              => rom_byte,
      rom_req               => rom_req,
      rom_ack               => rom_ack,

      romsize               => romsize,
      romwrite_data         => romwrite_data,
      romwrite_addr         => romwrite_addr,
      romwrite_wren         => romwrite_wren,

      bios_wraddr           => bios_wraddr,
      bios_wrdata           => bios_wrdata,
      bios_wr               => bios_wr,

      pixel_out_addr        => pixel_addr_i,
      pixel_out_data        => pixel_data,
      pixel_out_we          => pixel_we,

      audio_l               => audio_l,
      audio_r               => audio_r,

      fastforward           => '0',
      turbo                 => '0',
      speedselect           => "00",
      fpsoverlay_on         => '0',

      JoyUP                 => joy_up,
      JoyDown               => joy_down,
      JoyLeft               => joy_left,
      JoyRight              => joy_right,
      Option1               => option1,
      Option2               => option2,
      KeyB                  => key_b,
      KeyA                  => key_a,
      KeyPause              => key_pause,

      comm_rx               => '1',
      comm_tx               => open,

      increaseSSHeaderCount => '0',
      save_state            => '0',
      load_state            => '0',
      savestate_number      => 0,
      state_loaded          => open,
      SAVE_out_Din          => open,
      SAVE_out_Dout         => (others => '0'),
      SAVE_out_Adr          => open,
      SAVE_out_rnw          => open,
      SAVE_out_ena          => open,
      SAVE_out_be           => open,
      SAVE_out_done         => '0',

      rewind_on             => '0',
      rewind_active         => '0',

      cheat_clear           => '0',
      cheats_enabled        => '0',
      cheat_on              => '0',
      cheat_in              => (others => '0'),
      cheats_active         => open
   );

end architecture;
