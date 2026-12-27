# MERA-400 dla MiSTer FPGA

[English version](README.md)

Rdzeń [MERY-400](https://mera400.pl), polskiego 16-bitowego minikomputera produkowanego w latach 1976-1987,
następcy [K-202](https://mera400.pl/K-202) Jacka Karpińskiego, zaprojektowanego na przełomie lat 1973/74
przez zespół, który zbudował K-202.
Procesor to [mera400f](https://github.com/jakubfi/mera400f) Jakuba Filipowicza: odtworzenie oryginalnej
jednostki centralnej ze schematów, sygnał po sygnale. Ten projekt dodaje to, czego wokół niej potrzebuje
MiSTer: pamięć, kanał znakowy z terminalem operatora i stacjami dyskietek 8", obraz pulpitu technicznego
i klawiaturę. Jako MX-16 (późniejsza wersja maszyny) ma też pamięć MEGA i procesor peryferyjny MULTIX
z dyskiem Winchester, czyli to, czego potrzebuje system operacyjny CROOK-5.

![Terminal i pulpit techniczny](docs/img/hello.png)

## Stan

**Sprawdzone w symulacji i na prawdziwym MiSTerze (DE10-Nano).** Na MiSTerze sprawdzono: ładowanie programów i terminal, start z dyskietki testowej, zapis na dyskietkę i na dysk Winchester, start CROOK-5 z obrazu dysku Winchester na maszynie MX-16 oraz programy CROOK-5, w tym BASIC (zobacz [docs/TESTS.pl.md](docs/TESTS.pl.md)).

| Część | Stan |
|---|---|
| Procesor z arytmetyką zmiennoprzecinkową (AWP) | w symulacji przechodzi 353 z 358 programów testowych em400, które ta maszyna może wykonać, w tym fabryczne testy procesora TP, TPZ i T8K. Cztery z pięciu, które nie przechodzą, to przypadki zaokrągleń dodawania i odejmowania zmiennoprzecinkowego. Kolejne 17 wymaga sprzętu, którego tu nie ma ([szczegóły](docs/TESTS.pl.md)). |
| Pamięć | MERA-400: 64 k słów (dwa moduły Elwro po 32 k). MX-16: 32 k słów Elwro i 128 k słów MEGA (dwa moduły) z PROM-em startowym. Mapę stron ustawia program. |
| Zmiany procesora MX-16 | 17-bitowe adresowanie bajtów, zegar na przerwaniu 11, włączane rozkazem CRON; przechodzi 9 z 10 testów em400, dziesiąty zależy od kolejności dostępów do pamięci, której procesor odtworzony z bramek nie ma ([szczegóły](docs/TESTS.pl.md)) |
| MULTIX z dyskiem Winchester | mały procesor RISC-V (PicoRV32) wykonuje program, który robi to, co MULTIX w em400; przechodzi wszystkie 35 testów em400 |
| Kanał znakowy 15 | sterownik terminala UZ-DAT (urządzenie 4 albo 0), sterownik UZ-FX z czterema stacjami dyskietek 8" SP45DE (urządzenie 2; w MX-16 urządzenie 6); przechodzi wszystkie 20 testów em400 dla nich |
| Terminal | 80x24 znaków na HDMI/VGA, klawiatura PC; 200 ostatnich wierszy można przewijać |
| Pulpit techniczny | lampki i klucze na ekranie, obsługa z klawiatury, z listą klawiszy i monitorem pamięci |
| Start z dyskietki | fabryczna dyskietka testowa (TP/T8K) startuje w symulacji i na prawdziwym MiSTerze |
| Kompilacja Quartusem | kompiluje się dla DE10-Nano, wymagania czasowe spełnione |
| System operacyjny CROOK-5 | startuje w symulacji z obrazu dysku z mera400.pl: pytania o godzinę i datę, logowanie jako BOSS, znak zachęty. Wypisuje to samo co w em400. Na prawdziwym MiSTerze uruchomiono HELP, LIST, PINF, USR, TM, CHD, EXM, MTC, CEMMA i BASIC. |

## Instalacja

Skopiuj najnowszy `releases/MERA400_RRRRMMDD.rbf` do folderu `_Computer` na karcie SD MiSTera. Programy
i obrazy dyskietek włóż do `games/MERA400`. Z plikiem `downloader_MERA400_MiSTer.ini` obok `downloader.ini`
MiSTer Downloader sam aktualizuje rdzeń. Skrypt `get_mera400_files.sh` (włóż go do `Scripts`) pobiera
i sprawdza PROM pamięci MEGA i obraz dysku z CROOK-5 dla maszyny MX-16.

## Obsługa

Górna część ekranu to terminal operatora. Pod nim jest pulpit techniczny: lampki danych (szyna W), klucze
danych, lampki stanu i przełącznik rejestrów.

| Klawisz | Działanie |
|---|---|
| F1 | tryb klawiatury: pisanie na terminalu albo pulpit; pulpit pokazuje bieżący tryb |
| F2 | START / STOP |
| F3 | STEP (krok) |
| F4 | MODE (tryb) |
| F5 | CLEAR (zerowanie) |
| F6 | LOAD (klucze danych do wybranego rejestru) |
| F7 / F8 | FETCH / STORE (słowo pamięci spod adresu w AR) |
| F9 | CYCLE (cykl) |
| F10 | BIN (wczytywanie binarne z urządzenia, którego rozkaz czytania jest w IC) |
| F11 | OPRQ (zgłoszenie operatora) |
| F12 | menu MiSTera |
| Page Up, Page Down, kółko myszy | przewijają tekst terminala wstecz i w przód (pamiętanych jest 200 ostatnich wierszy) |

Gdy klawiatura jest na pulpicie (F1) albo gdy podczas pisania trzymany jest Alt: `Q W E R T Y U I` przełączają
klucze danych 0-7, a `A S D F G H J K` klucze 8-15 (litera jest pokazana na pulpicie obok każdego klucza),
Backspace opuszcza wszystkie klucze danych, strzałki obracają przełącznik rejestrów, `C` włącza i wyłącza zegar
(CLOCK), `N` to STOP\*N. `M` bierze adres monitora pamięci z kluczy danych, `,` i `.` przesuwają go o 16 słów wstecz i w przód.
Wpisanie znaku wraca do najnowszego tekstu terminala.

Podczas pisania pulpit jest mały (5 wierszy pod 25 wierszami tekstu). Gdy klawiatura jest na pulpicie albo
trzymany jest Alt, pulpit rośnie do 8 wierszy: wypisuje wtedy swoje klawisze i pokazuje monitor pamięci, czyli
16 słów pamięci tak, jak są zapisane (adres 0 to pierwsze słowo pierwszego modułu Elwro; można pokazać pierwsze
64k słów), czytanych na bieżąco podczas pracy maszyny.

![Pulpit z klawiszami i monitorem pamięci](docs/img/panel-monitor-mister.png)

Na terminalu Caps Lock jest na początku włączony (większość programów MERY-400 oczekuje wielkich liter),
Ctrl z literą wysyła znak sterujący, Delete wysyła DEL.

Menu (F12):

- **Machine** (maszyna): MERA-400 albo MX-16. Zmiana uruchamia maszynę od nowa. MX-16 startuje program
  z PROM-u pamięci MEGA, który ładuje system operacyjny z dysku Winchester.
- **Winchester (MX-16)**: surowy obraz dysku, 20 152 320 bajtów (615 cylindrów, 4 głowice, 16 sektorów po
  512 bajtów), taki jak w em400. Wybranie obrazu uruchamia MX-16 od nowa.
- **MEGA PROM (MX-16)**: ładuje inny plik PROM-u; `boot.rom` z `games/MERA400` ładuje się przy starcie.
  W pliku jest PROM pamięci MEGA, a za nim PROM zegara czasu rzeczywistego.
- **Floppy 0-3**: surowe obrazy dyskietek 8", 256 256 bajtów (77 ścieżek po 26 sektorów po 128 bajtów).
- **Boot from floppy 0**: robi to, co robił operator: CLEAR, AR = 0, rozkaz czytania dyskietki do IC, BIN, potem
  IC = 0 i START.
- **Load program**: plik `.bin` trafia do pamięci od adresu 0 (dwa bajty na słowo, starszy pierwszy: wyjście
  "raw" asemblera emas) i jest uruchamiany.
- **Local echo** (echo lokalne): pokazuje to, co piszesz. CROOK-5 go potrzebuje (nie odsyła wpisanych
  znaków); programy, które same robią echo, jak `hello.bin`, nie. **Auto** włącza je w MX-16 i wyłącza
  w MERA-400.
- **Terminal device**: 15:4 (jak w CROOK-5 i em400) albo 15:0 (jak w niektórych małych programach).
- **Speed** (szybkość): Fastest (około 5 razy szybciej niż oryginał) albo Original (blisko prawdziwej maszyny:
  około 2,6 µs na prosty rozkaz).
- **Real-time clock** (zegar czasu rzeczywistego): zegar MECLO-400 jako urządzenie 15:0. Bierze datę
  i godzinę z MiSTera (z jego płytki RTC albo z sieci), a CROOK-5 startuje z nimi i o nic nie pyta. Zegar jest
  tylko wtedy, gdy `boot.rom` zawiera PROM zegara (CROOK-5 ładuje z niego swój program obsługi zegara)
  i terminal nie jest urządzeniem 15:0. Zegar nie ma roku: CROOK-5 pokazuje rok zapisany na swoim dysku.
- **Timer after reset** (zegar po zerowaniu), **Terminal speed** (szybkość terminala), **Screen colour**
  (kolor ekranu).

`software/hello.bin` to pierwszy program na próbę: wita się i powtarza to, co piszesz.

## CROOK-5

1. Uruchom `get_mera400_files.sh` na MiSTerze. Tworzy `boot.rom` (PROM pamięci MEGA i PROM zegara, wzięte
   ze źródeł em400; `boot.rom` zrobiony tym skryptem przed 2026-12-27 nie ma PROM-u zegara i zostanie zastąpiony)
   i pobiera `crook5-p8f-1.1.1.img` z [mera400.pl](https://mera400.pl). Żadnego z tych plików nie ma
   w repozytorium. Na PC to samo robi `tools/get_sources.sh`, do folderu `zrodla/`.
2. Oba pliki muszą być w `games/MERA400` na karcie SD (skrypt je tam wkłada).
3. W menu ustaw **Machine: MX-16** i wybierz obraz w **Winchester (MX-16)**. (Do wydania 20261229 trzeba
   też ustawić **Local echo: On**, inaczej nie widać wpisywanego tekstu.)
4. Z zegarem czasu rzeczywistego CROOK-5 bierze czas z niego. Bez zegara (Real-time clock: Off, starszy
   `boot.rom` albo wydanie sprzed 20261230) CROOK-5 pyta `SET TIME ,PLEASE :`. Podaj godzinę i minuty
   rozdzielone spacją, na przykład `12 00`, a na pytanie o datę odpowiedz Enterem (albo datą w pokazanej
   postaci).
5. Na `I'M CROOK-5 AND WHO ARE YOU ?` wpisz `BOSS` (albo `LIBRAR`); hasła nie ma.

Przy pytaniach pisz powoli: system przyjmuje znak tylko wtedy, gdy na niego czeka. Zmiany są zapisywane
w pliku obrazu. W MX-16 sterownik dyskietek jest urządzeniem 15:6, a nie 15:2: ten CROOK-5 czyta 15:2
i 15:3 jako terminale. `HELP` wypisuje polecenia, `LIF` wypisuje zbiory.

## Programy

- [mera400.pl](https://mera400.pl) ma dokumentację oraz dyskietkę z testami procesora i pamięci
  [tp-t8k.img](https://mera400.pl/img/tp-t8k.img).
- [emas](https://github.com/jakubfi/emas) to asembler dla MERY-400; `software/hello.asm` pokazuje, jak
  program rozmawia z terminalem.

- `software/floptest.bin` zapisuje cztery sektory na Floppy 0, czyta je z powrotem i wypisuje
  `FLOPPY WRITE OK`. Zmienia obraz dyskietki.
- `software/awptest.bin` wykonuje każdy rozkaz arytmometru (mnożenie, dzielenie, arytmetyka 32-bitowa
  i zmiennoprzecinkowa) i przy każdym wypisuje `ok` albo `BAD`.

W tym repozytorium nie ma oprogramowania MERY-400, poza przykładami w `software/`.

## Wydania

| Plik | Co się zmieniło |
|---|---|
| `MERA400_20261230.rbf` | Zegar czasu rzeczywistego (MECLO-400) ustawiany z MiSTera: CROOK-5 startuje z prawdziwą datą i godziną; potrzebny jest nowy `boot.rom` (uruchom ponownie `get_mera400_files.sh`). Echo lokalne ma ustawienie Auto, domyślne: włączone w MX-16, więc tekst wpisywany w CROOK-5 widać bez wchodzenia do menu. |
| `MERA400_20261229.rbf` | Rozkazy zmiennoprzecinkowe pod rząd nie zawieszają już procesora (BASIC pod CROOK-5 działa). Alt+klawisz obsługuje pulpit, pojedyncze klucze danych, lista klawiszy i monitor pamięci na pulpicie, przewijanie tekstu terminala. |
| `MERA400_20261228.rbf` | W MX-16 sterownik dyskietek jest urządzeniem 15:6, więc CROOK-5 startuje z dyskietką w stacji. |
| `MERA400_20261227.rbf` | Pierwsze wydanie: MERA-400 i MX-16 z CROOK-5; poprawiony start z dyskietki po wcześniejszym uruchomieniu programu. |

Liczba to numer wydania w postaci daty; wszystkie zbudowano 2026-12-27.

## Foldery

| Folder | Zawartość |
|---|---|
| `rtl/` | rdzeń (SystemVerilog) |
| `rtl/mera400f/` | procesor Jakuba Filipowicza, z wypisanymi [zmianami](rtl/mera400f/README.md) |
| `rtl/picorv32/` | procesor PicoRV32 Claire Wolf, bez zmian, używany w MULTIX-ie |
| `firmware/` | program procesora MULTIX-a (C); `make -C firmware` buduje go do `rtl/multix_fw*.hex` |
| `sys/` | rama MiSTera |
| `sim/` | symulacja w C++ (Verilator) i program uruchamiający testy |
| `software/` | przykładowy program |
| `releases/` | skompilowany rdzeń |
| `tools/` | skrypt kompilacji, generatory czcionki i obrazu pulpitu, `make_db.py` dla bazy Downloadera |
| `docs/` | [testy](docs/TESTS.pl.md), [sprzęt](docs/HARDWARE.pl.md) |
| `zrodla/` | cudze źródła, pobierane przez `tools/get_sources.sh`, poza repozytorium |

## Kompilacja i testy

- `tools/compile.sh` kompiluje rdzeń w Dockerze (obraz `theypsilon/quartus-lite-c5:17.0.2`) i zostawia
  `build/MERA400_RRRRMMDD.rbf`.
- `tools/get_sources.sh` pobiera testy em400, buduje asembler emas, tworzy `zrodla/boot.rom` i pobiera obraz
  dysku CROOK-5.
- `make -C sim obj_mx/test_cpu`, a potem z głównego folderu
  `sim/obj_mx/test_cpu - -ic 0xf000 -clock -elwro 1 -mega -mod -multix -prom zrodla/boot.rom -winch zrodla/images/crook/crook5-p8f-1.1.1.img -termdev 4 -nohlt -max 500000000 -quiet 20000000 -type $'12 00\r\rBOSS\r' -out out.txt`
  startuje CROOK-5 na symulowanym MX-16 (około godziny) i zapisuje w `out.txt` to, co wypisał terminal.
- `make -C sim obj_cpu/test_cpu && sim/run_tests.py` uruchamia programy testowe em400 na symulowanej maszynie.
- `make -C sim obj_sys/test_sys`, a potem z głównego folderu
  `sim/obj_sys/test_sys -bin software/hello.bin -ms 150 -type "Hello" -ms 30 -shot screen.ppm`
  uruchamia całą maszynę z terminalem i klawiaturą i zapisuje ekran.
- `sim/compare_em400.py em400 software/hello.bin "tekst"` uruchamia program w emulatorze
  [em400](https://github.com/jakubfi/em400) i w symulowanym rdzeniu, wpisuje w obu ten sam tekst i porównuje
  to, co wypisują.

## Licencja i podziękowania

GNU GPL w wersji 2 lub późniejszej dla plików tego projektu; `rtl/mera400f/` ma GPL w wersji 2;
`rtl/picorv32/` ma licencję ISC; rama MiSTera w `sys/` ma własne noty.

- Procesor: [mera400f](https://github.com/jakubfi/mera400f), Jakub Filipowicz.
- Sterowniki wejścia-wyjścia zachowują się tak jak w emulatorze [em400](https://github.com/jakubfi/em400),
  też Jakuba Filipowicza, i są sprawdzane jego testami.
- Procesor MULTIX-a: [PicoRV32](https://github.com/YosysHQ/picorv32), Claire Xenia Wolf.
- Czcionka: Terminus Font, SIL Open Font License 1.1.
- Rama MiSTera: projekt MiSTer.
