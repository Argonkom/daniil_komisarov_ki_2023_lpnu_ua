--------------------------------------------------------------------------------
-- Лабораторна робота №3, варіант 9: протокол SPI, мова VHDL
-- Модуль : spi_master  (передавач, Tx)
-- Автор  : Комісаров Д.О., КІ-404
--
-- Опис:
--   Master-пристрій SPI. Генерує тактовий сигнал SCK (дільник системної
--   частоти), керує лінією вибору SS_n, видає дані на MOSI і одночасно
--   приймає відповідь веденого з лінії MISO (SPI є повнодуплексним).
--   Підтримуються всі чотири режими SPI (CPOL/CPHA) та довільна розрядність
--   слова. Передача — старшим бітом уперед (MSB first).
--
--   f_SCK = f_clk / (2 * CLK_DIV)
--   Приклад: f_clk = 50 МГц, CLK_DIV = 5  ->  f_SCK = 5 МГц
--
-- Автомат станів (FSM):
--   IDLE     : SS_n = 1, SCK = CPOL; очікування імпульсу start
--   SETUP    : SS_n = 0, на MOSI виставлено MSB; витримка t_setup (CLK_DIV тактів)
--   TRANSFER : 2*DATA_WIDTH фронтів SCK; на фронтах вибірки — читання MISO,
--              на фронтах зсуву — видача наступного біта на MOSI
--   HOLD     : витримка t_hold після останнього фронту SCK, потім SS_n = 1
--   DONE     : імпульс done, прийняте слово на rx_data; пауза між словами
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
 
entity spi_master is
  generic (
    DATA_WIDTH : positive  := 8;    -- розрядність слова, біт
    CLK_DIV    : positive  := 5;    -- кількість тактів clk на півперіод SCK (>= 2)
    CPOL       : std_logic := '0';  -- полярність SCK у стані спокою
    CPHA       : std_logic := '0'   -- фаза: '0' - вибірка на передньому фронті,
                                    --       '1' - вибірка на задньому фронті
  );
  port (
    -- системні сигнали
    clk     : in  std_logic;                                  -- системна тактова частота
    rst     : in  std_logic;                                  -- синхронне скидання, активний '1'
    -- інтерфейс користувача
    start   : in  std_logic;                                  -- запуск передачі (імпульс 1 такт)
    tx_data : in  std_logic_vector(DATA_WIDTH-1 downto 0);    -- слово для передачі
    rx_data : out std_logic_vector(DATA_WIDTH-1 downto 0);    -- прийняте від веденого слово
    busy    : out std_logic;                                  -- '1' - іде обмін
    done    : out std_logic;                                  -- імпульс: обмін завершено
    -- лінії SPI
    sck     : out std_logic;                                  -- тактовий сигнал SPI
    mosi    : out std_logic;                                  -- Master Out Slave In
    miso    : in  std_logic;                                  -- Master In Slave Out
    ss_n    : out std_logic                                   -- вибір веденого, активний '0'
  );
end entity spi_master;
 
architecture rtl of spi_master is
 
  type state_t is (IDLE, SETUP, TRANSFER, HOLD, DONE_ST);
  signal state    : state_t := IDLE;
 
  -- лічильник дільника частоти (0 .. CLK_DIV-1)
  signal div_cnt  : natural range 0 to CLK_DIV-1 := 0;
  -- номер фронту SCK у кадрі (0 .. 2*DATA_WIDTH-1);
  -- парні номери - передні (leading) фронти, непарні - задні (trailing)
  signal edge_cnt : natural range 0 to 2*DATA_WIDTH-1 := 0;
 
  signal tx_shift : std_logic_vector(DATA_WIDTH-1 downto 0) := (others => '0'); -- зсувний регістр передачі
  signal rx_shift : std_logic_vector(DATA_WIDTH-1 downto 0) := (others => '0'); -- зсувний регістр прийому
  signal rx_reg   : std_logic_vector(DATA_WIDTH-1 downto 0) := (others => '0'); -- вихідний регістр прийому
 
  signal sck_r    : std_logic := CPOL;
  signal mosi_r   : std_logic := '0';
  signal ss_r     : std_logic := '1';
  signal done_r   : std_logic := '0';
 
begin
 
  assert CLK_DIV >= 2
    report "spi_master: CLK_DIV must be >= 2" severity failure;
 
  process (clk)
    variable leading : boolean;   -- поточний фронт SCK передній?
    variable sample  : boolean;   -- на цьому фронті читаємо MISO?
  begin
    if rising_edge(clk) then
      done_r <= '0';
 
      if rst = '1' then
        state    <= IDLE;
        div_cnt  <= 0;
        edge_cnt <= 0;
        sck_r    <= CPOL;
        mosi_r   <= '0';
        ss_r     <= '1';
        tx_shift <= (others => '0');
        rx_shift <= (others => '0');
        rx_reg   <= (others => '0');
      else
        case state is
 
          ------------------------------------------------------------------
          when IDLE =>
            sck_r <= CPOL;
            ss_r  <= '1';
            if start = '1' then
              tx_shift <= tx_data;
              mosi_r   <= tx_data(DATA_WIDTH-1);   -- MSB виставляється до першого фронту
              ss_r     <= '0';                     -- вибір веденого
              div_cnt  <= 0;
              state    <= SETUP;
            end if;
 
          ------------------------------------------------------------------
          when SETUP =>                            -- t_setup: SS_n -> перший фронт SCK
            if div_cnt = CLK_DIV-1 then
              div_cnt  <= 0;
              edge_cnt <= 0;
              state    <= TRANSFER;
            else
              div_cnt <= div_cnt + 1;
            end if;
 
          ------------------------------------------------------------------
          when TRANSFER =>
            if div_cnt = CLK_DIV-1 then
              div_cnt <= 0;
              sck_r   <= not sck_r;                -- формуємо черговий фронт SCK
 
              leading := (edge_cnt mod 2 = 0);
              -- CPHA=0: вибірка на передньому, зсув на задньому фронті
              -- CPHA=1: зсув на передньому, вибірка на задньому фронті
              sample  := (leading and CPHA = '0') or ((not leading) and CPHA = '1');
 
              if sample then
                rx_shift <= rx_shift(DATA_WIDTH-2 downto 0) & miso;
              elsif edge_cnt /= 0 then
                -- зсув: на MOSI виставляється наступний біт
                -- (для CPHA=1 перший передній фронт лише підтверджує MSB)
                tx_shift <= tx_shift(DATA_WIDTH-2 downto 0) & '0';
                mosi_r   <= tx_shift(DATA_WIDTH-2);
              end if;
 
              if edge_cnt = 2*DATA_WIDTH-1 then
                state <= HOLD;                     -- останній фронт кадру
              else
                edge_cnt <= edge_cnt + 1;
              end if;
            else
              div_cnt <= div_cnt + 1;
            end if;
 
          ------------------------------------------------------------------
          when HOLD =>                             -- t_hold: останній фронт -> SS_n = 1
            if div_cnt = CLK_DIV-1 then
              div_cnt <= 0;
              ss_r    <= '1';
              rx_reg  <= rx_shift;
              done_r  <= '1';
              state   <= DONE_ST;
            else
              div_cnt <= div_cnt + 1;
            end if;
 
          ------------------------------------------------------------------
          when DONE_ST =>                          -- мінімальна пауза SS_n = 1 між словами
            if div_cnt = CLK_DIV-1 then
              div_cnt <= 0;
              state   <= IDLE;
            else
              div_cnt <= div_cnt + 1;
            end if;
 
        end case;
      end if;
    end if;
  end process;
 
  -- вихідні сигнали
  sck     <= sck_r;
  mosi    <= mosi_r;
  ss_n    <= ss_r;
  rx_data <= rx_reg;
  done    <= done_r;
  busy    <= '0' when state = IDLE else '1';
 
end architecture rtl;
