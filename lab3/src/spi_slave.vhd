--------------------------------------------------------------------------------
-- Лабораторна робота №3, варіант 9: протокол SPI, мова VHDL
-- Модуль : spi_slave  (приймач, Rx)
-- Автор  : Комісаров Д.О., КІ-404
--
-- Опис:
--   Slave-пристрій SPI, що працює в домені системної частоти clk.
--   Вхідні лінії SCK, SS_n, MOSI асинхронні відносно clk, тому кожна з них
--   проходить через двотригерний синхронізатор (захист від метастабільності).
--   Фронти SCK виявляються порівнянням поточного і попереднього значень.
--   Приймач збирає біти MOSI у зсувному регістрі на фронтах вибірки і після
--   DATA_WIDTH бітів видає слово на rx_data з імпульсом rx_valid.
--   Одночасно ведений передає слово tx_data на лінію MISO (повний дуплекс).
--
--   Обмеження: через затримку синхронізатора (3 такти clk) частота SCK
--   не повинна перевищувати f_clk / 8.
--
-- Логіка роботи приймача:
--   SS_n 1->0     : початок кадру; скидання лічильника бітів,
--                   завантаження tx_data у регістр передачі (MSB -> MISO)
--   фронт вибірки : rx_shift <= rx_shift & MOSI; bit_cnt + 1;
--                   при bit_cnt = DATA_WIDTH - rx_data <= слово, rx_valid = 1
--   фронт зсуву   : на MISO виставляється наступний біт
--                   (CPHA=1: перший передній фронт лише підтверджує MSB)
--   SS_n = 1      : MISO у третьому стані 'Z'
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
 
entity spi_slave is
  generic (
    DATA_WIDTH : positive  := 8;    -- розрядність слова, біт
    CPOL       : std_logic := '0';  -- полярність SCK у стані спокою
    CPHA       : std_logic := '0'   -- фаза SCK (див. spi_master)
  );
  port (
    -- системні сигнали
    clk      : in  std_logic;                                 -- системна тактова частота
    rst      : in  std_logic;                                 -- синхронне скидання, активний '1'
    -- лінії SPI
    sck      : in  std_logic;                                 -- тактовий сигнал від master
    ss_n     : in  std_logic;                                 -- вибір пристрою, активний '0'
    mosi     : in  std_logic;                                 -- дані від master
    miso     : out std_logic;                                 -- дані до master ('Z', якщо не вибраний)
    -- інтерфейс користувача
    tx_data  : in  std_logic_vector(DATA_WIDTH-1 downto 0);   -- слово-відповідь для master
    rx_data  : out std_logic_vector(DATA_WIDTH-1 downto 0);   -- прийняте слово
    rx_valid : out std_logic;                                 -- імпульс: прийнято повне слово
    selected : out std_logic                                  -- '1' - пристрій вибрано (іде кадр)
  );
end entity spi_slave;
 
architecture rtl of spi_slave is
 
  -- двотригерні синхронізатори + третій тригер для виявлення фронтів
  signal sck_sync  : std_logic_vector(2 downto 0) := (others => CPOL);
  signal ss_sync   : std_logic_vector(2 downto 0) := (others => '1');
  signal mosi_sync : std_logic_vector(1 downto 0) := (others => '0');
 
  signal tx_shift  : std_logic_vector(DATA_WIDTH-1 downto 0) := (others => '0'); -- регістр передачі
  signal rx_shift  : std_logic_vector(DATA_WIDTH-1 downto 0) := (others => '0'); -- регістр прийому
  signal rx_reg    : std_logic_vector(DATA_WIDTH-1 downto 0) := (others => '0'); -- прийняте слово
  signal bit_cnt   : natural range 0 to DATA_WIDTH-1 := 0;                       -- лічильник бітів
  signal first     : std_logic := '1';     -- '1' - ще не було жодного фронту зсуву в кадрі
  signal valid_r   : std_logic := '0';
 
  -- комбінаційні сигнали виявлення подій
  signal sck_rise, sck_fall   : std_logic;
  signal leading, trailing    : std_logic;
  signal sample_e, shift_e    : std_logic;
  signal ss_fall, active      : std_logic;
 
begin
 
  -- фронти синхронізованого SCK
  sck_rise <= '1' when sck_sync(2 downto 1) = "01" else '0';
  sck_fall <= '1' when sck_sync(2 downto 1) = "10" else '0';
 
  -- передній (leading) фронт - вихід SCK зі стану спокою CPOL
  leading  <= sck_rise when CPOL = '0' else sck_fall;
  trailing <= sck_fall when CPOL = '0' else sck_rise;
 
  -- фронт вибірки MOSI і фронт зсуву MISO залежно від CPHA
  sample_e <= leading  when CPHA = '0' else trailing;
  shift_e  <= trailing when CPHA = '0' else leading;
 
  ss_fall  <= '1' when ss_sync(2 downto 1) = "10" else '0';
  active   <= not ss_sync(1);
 
  process (clk)
  begin
    if rising_edge(clk) then
      -- синхронізація асинхронних входів
      sck_sync  <= sck_sync(1 downto 0) & sck;
      ss_sync   <= ss_sync(1 downto 0)  & ss_n;
      mosi_sync <= mosi_sync(0) & mosi;
 
      valid_r <= '0';
 
      if rst = '1' then
        tx_shift <= (others => '0');
        rx_shift <= (others => '0');
        rx_reg   <= (others => '0');
        bit_cnt  <= 0;
        first    <= '1';
      elsif ss_fall = '1' then
        -- початок кадру
        tx_shift <= tx_data;
        bit_cnt  <= 0;
        first    <= '1';
      elsif active = '1' then
        -- прийом біта
        if sample_e = '1' then
          rx_shift <= rx_shift(DATA_WIDTH-2 downto 0) & mosi_sync(1);
          if bit_cnt = DATA_WIDTH-1 then
            rx_reg   <= rx_shift(DATA_WIDTH-2 downto 0) & mosi_sync(1);
            valid_r  <= '1';
            bit_cnt  <= 0;
          else
            bit_cnt  <= bit_cnt + 1;
          end if;
        end if;
        -- передача біта
        if shift_e = '1' then
          first <= '0';
          if not (CPHA = '1' and first = '1') then
            tx_shift <= tx_shift(DATA_WIDTH-2 downto 0) & '0';
          end if;
        end if;
      end if;
    end if;
  end process;
 
  miso     <= tx_shift(DATA_WIDTH-1) when ss_n = '0' else 'Z';
  rx_data  <= rx_reg;
  rx_valid <= valid_r;
  selected <= active;
 
end architecture rtl;
