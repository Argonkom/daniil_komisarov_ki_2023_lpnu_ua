--------------------------------------------------------------------------------
-- Лабораторна робота №3, варіант 9: протокол SPI, мова VHDL
-- Модуль : tb_spi  (тестбенч)
-- Автор  : Комісаров Д.О., КІ-404
--
-- Тестбенч імітує зовнішнє середовище:
--   * генерує системну тактову частоту clk = 50 МГц і сигнал скидання rst;
--   * для кожного з чотирьох режимів SPI (CPOL/CPHA = 00, 01, 10, 11)
--     створює пару spi_master (Tx) + spi_slave (Rx) з'єднаних лініями
--     SCK / MOSI / MISO / SS_n;
--   * подає тестові слова на вхід передавача master (tx_data);
--   * імітує передачу даних від іншого пристрою: ведений одночасно
--     повертає master власні слова через MISO (перевірка приймача master);
--   * перевіряє:
--       1) слово, прийняте slave (rx_data), = слово, передане master;
--       2) слово, прийняте master (rx_data), = слово-відповідь slave;
--       3) незалежний монітор лінії відновлює біти MOSI/MISO безпосередньо
--          на фронтах вибірки SCK і порівнює з очікуваними (контроль
--          формату потоку бітів, MSB first);
--       4) у стані спокою (SS_n = 1) SCK = CPOL.
--   Підсумок: кількість помилок; "TEST PASSED", якщо помилок немає.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
 
entity tb_spi is
end entity tb_spi;
 
architecture sim of tb_spi is
 
  constant CLK_PERIOD : time     := 20 ns;   -- 50 МГц
  constant DATA_WIDTH : positive := 8;
  constant CLK_DIV    : positive := 5;       -- f_SCK = 50 / (2*5) = 5 МГц
 
  subtype word_t is std_logic_vector(DATA_WIDTH-1 downto 0);
  type word_arr_t is array (natural range <>) of word_t;
 
  -- слова, які передає master (MOSI)
  constant M_WORDS : word_arr_t := (x"A1", x"4D", x"E8", x"00", x"FF", x"96", x"C5", x"09");
  -- слова-відповіді, які передає slave (MISO)
  constant S_WORDS : word_arr_t := (x"5E", x"B2", x"17", x"FF", x"00", x"69", x"3A", x"F6");
  constant N_WORDS : natural := M_WORDS'length;
 
  type int_arr_t is array (0 to 3) of natural;
 
  signal clk      : std_logic := '0';
  signal rst      : std_logic := '1';
  signal sim_end  : boolean   := false;
  signal finished : std_logic_vector(0 to 3) := (others => '0');
  signal errors   : int_arr_t := (others => 0);
 
begin
 
  -- генератор тактового сигналу
  clk <= not clk after CLK_PERIOD/2 when not sim_end else '0';
 
  -- сигнал скидання: 5 тактів
  rst <= '1', '0' after 5*CLK_PERIOD;
 
  ------------------------------------------------------------------------------
  -- пара master/slave для кожного режиму SPI
  ------------------------------------------------------------------------------
  g_mode : for MODE in 0 to 3 generate
    constant C_CPOL : std_logic := std_logic(to_unsigned(MODE, 2)(1));
    constant C_CPHA : std_logic := std_logic(to_unsigned(MODE, 2)(0));
 
    -- лінії SPI
    signal sck, mosi, miso, ss_n : std_logic;
    -- інтерфейс master
    signal m_start   : std_logic := '0';
    signal m_tx      : word_t    := (others => '0');
    signal m_rx      : word_t;
    signal m_busy    : std_logic;
    signal m_done    : std_logic;
    -- інтерфейс slave
    signal s_tx      : word_t    := (others => '0');
    signal s_rx      : word_t;
    signal s_valid   : std_logic;
    signal s_sel     : std_logic;
    -- лічильники помилок окремих перевірок
    signal err_m, err_s, err_mon : natural := 0;
    signal s_count   : natural := 0;     -- кількість слів, прийнятих slave
    signal stim_done : boolean := false;
  begin
 
    u_master : entity work.spi_master
      generic map (DATA_WIDTH => DATA_WIDTH, CLK_DIV => CLK_DIV, CPOL => C_CPOL, CPHA => C_CPHA)
      port map (clk => clk, rst => rst, start => m_start, tx_data => m_tx, rx_data => m_rx,
                busy => m_busy, done => m_done,
                sck => sck, mosi => mosi, miso => miso, ss_n => ss_n);
 
    u_slave : entity work.spi_slave
      generic map (DATA_WIDTH => DATA_WIDTH, CPOL => C_CPOL, CPHA => C_CPHA)
      port map (clk => clk, rst => rst, sck => sck, ss_n => ss_n, mosi => mosi, miso => miso,
                tx_data => s_tx, rx_data => s_rx, rx_valid => s_valid, selected => s_sel);
 
    -- стимули: подача слів на master, перевірка прийнятого master слова
    p_stim : process
      variable e : natural := 0;
    begin
      wait until rst = '0';
      wait until rising_edge(clk);
      for i in 0 to N_WORDS-1 loop
        -- чекаємо готовності master
        while m_busy = '1' loop
          wait until rising_edge(clk);
        end loop;
        m_tx    <= M_WORDS(i);
        s_tx    <= S_WORDS(i);
        m_start <= '1';
        wait until rising_edge(clk);
        m_start <= '0';
        -- чекаємо завершення обміну
        wait until rising_edge(clk) and m_done = '1';
        wait until rising_edge(clk);   -- rx_data оновлюється разом із done
        if m_rx /= S_WORDS(i) then
          e := e + 1;
          report "MODE " & integer'image(MODE) & ": master RX error, word " & integer'image(i) &
                 ": got 0x" & to_hstring(m_rx) & ", expected 0x" & to_hstring(S_WORDS(i))
            severity error;
        else
          report "MODE " & integer'image(MODE) & ": word " & integer'image(i) &
                 "  MOSI 0x" & to_hstring(M_WORDS(i)) & " -> slave,  MISO 0x" &
                 to_hstring(m_rx) & " -> master  OK";
        end if;
      end loop;
      err_m     <= e;
      stim_done <= true;
      wait;
    end process;
 
    -- перевірка приймача slave
    p_slave_chk : process
      variable k : natural := 0;
      variable e : natural := 0;
    begin
      loop
        wait until rising_edge(clk) and s_valid = '1';
        if k >= N_WORDS or s_rx /= M_WORDS(k) then
          e := e + 1;
          err_s <= e;
          report "MODE " & integer'image(MODE) & ": slave RX error, word " & integer'image(k) &
                 ": got 0x" & to_hstring(s_rx) severity error;
        end if;
        k := k + 1;
        s_count <= k;
      end loop;
    end process;
 
    -- незалежний монітор лінії SPI: відновлення бітів на фронтах вибірки
    p_monitor : process
      variable mo, mi : word_t;
      variable e      : natural := 0;
    begin
      for k in 0 to N_WORDS-1 loop
        wait until ss_n = '0';
        for b in DATA_WIDTH-1 downto 0 loop
          -- фронт вибірки: rising, якщо CPOL = CPHA (режими 0 і 3), інакше falling
          if C_CPOL = C_CPHA then
            wait until rising_edge(sck);
          else
            wait until falling_edge(sck);
          end if;
          mo(b) := mosi;
          mi(b) := miso;
        end loop;
        wait until ss_n = '1';
        if mo /= M_WORDS(k) or mi /= S_WORDS(k) then
          e := e + 1;
          report "MODE " & integer'image(MODE) & ": line monitor error, word " & integer'image(k) &
                 ": MOSI 0x" & to_hstring(mo) & ", MISO 0x" & to_hstring(mi) severity error;
        end if;
        wait for 0 ns;
        if sck /= C_CPOL then
          e := e + 1;
          report "MODE " & integer'image(MODE) & ": SCK idle level /= CPOL" severity error;
        end if;
        err_mon <= e;
      end loop;
      wait;
    end process;
 
    -- підсумок режиму
    p_fin : process
    begin
      wait until stim_done;
      wait for 10*CLK_PERIOD;
      if s_count /= N_WORDS then
        report "MODE " & integer'image(MODE) & ": slave received " & integer'image(s_count) &
               " words, expected " & integer'image(N_WORDS) severity error;
        errors(MODE) <= err_m + err_s + err_mon + 1;
      else
        errors(MODE) <= err_m + err_s + err_mon;
      end if;
      finished(MODE) <= '1';
      wait;
    end process;
 
  end generate g_mode;
 
  ------------------------------------------------------------------------------
  -- загальний підсумок
  ------------------------------------------------------------------------------
  p_summary : process
    variable total : natural := 0;
  begin
    wait until finished = "1111";
    wait for 1 ns;
    for m in 0 to 3 loop
      report "SPI mode " & integer'image(m) & ": " & integer'image(N_WORDS) &
             " words, errors = " & integer'image(errors(m));
      total := total + errors(m);
    end loop;
    if total = 0 then
      report "TEST PASSED: all " & integer'image(4*N_WORDS) & " transfers correct, 0 errors";
    else
      report "TEST FAILED: " & integer'image(total) & " errors" severity error;
    end if;
    sim_end <= true;
    wait;
  end process;
 
end architecture sim;
