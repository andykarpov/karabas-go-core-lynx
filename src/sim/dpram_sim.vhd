-- dpram for the simulation (GHDL run and ghdl --synth -> Verilator): the same
-- ports as rtl/lynx/dpram.vhd, but one write port (b wins over a) and two read
-- ports, all on clock_a (the machine clocks both ports with clk; port b writes
-- only while the BS93 loader runs, the CPU is in reset then).
library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all;
entity dpram is
  generic (addr_width : integer := 8; data_width : integer := 8);
  port (clock_a : in std_logic; clken_a : in std_logic := '1';
        address_a : in std_logic_vector(addr_width-1 downto 0);
        data_a : in std_logic_vector(data_width-1 downto 0);
        wren_a : in std_logic := '0'; q_a : out std_logic_vector(data_width-1 downto 0);
        clock_b : in std_logic; clken_b : in std_logic := '1';
        address_b : in std_logic_vector(addr_width-1 downto 0);
        data_b : in std_logic_vector(data_width-1 downto 0) := (others => '0');
        wren_b : in std_logic := '0'; q_b : out std_logic_vector(data_width-1 downto 0));
end dpram;
architecture sim of dpram is
  type mem_t is array(0 to 2**addr_width-1) of std_logic_vector(data_width-1 downto 0);
  signal mem : mem_t := (others => (others => '0'));
  signal we  : std_logic;
  signal wa  : std_logic_vector(addr_width-1 downto 0);
  signal wd  : std_logic_vector(data_width-1 downto 0);
begin
  we <= (wren_b and clken_b) or (wren_a and clken_a);
  wa <= address_b when (wren_b and clken_b) = '1' else address_a;
  wd <= data_b    when (wren_b and clken_b) = '1' else data_a;
  process (clock_a)
  begin
    if rising_edge(clock_a) then
      if we = '1' then mem(to_integer(unsigned(wa))) <= wd; end if;
      if clken_a = '1' then
        if wren_a = '1' and (wren_b and clken_b) = '0' then q_a <= data_a;
        else q_a <= mem(to_integer(unsigned(address_a))); end if;
      end if;
      if clken_b = '1' then
        if wren_b = '1' then q_b <= data_b;
        else q_b <= mem(to_integer(unsigned(address_b))); end if;
      end if;
    end if;
  end process;
end sim;
