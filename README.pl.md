# MERA-400 dla MiSTer FPGA

[English version](README.md)

Rdzeń [MERY-400](https://mera400.pl), polskiego 16-bitowego minikomputera produkowanego w latach 1976-1987.
Procesor to [mera400f](https://github.com/jakubfi/mera400f) Jakuba Filipowicza: odtworzenie oryginalnej
jednostki centralnej ze schematów, sygnał po sygnale. Ten projekt dodaje to, czego wokół niej potrzebuje
MiSTer: pamięć, kanał znakowy z terminalem operatora i stacjami dyskietek 8", obraz pulpitu technicznego
i klawiaturę.

![Terminal i pulpit techniczny](docs/img/hello.png)

## Stan

**Sprawdzone tylko w symulacji. Rdzeń nie był jeszcze uruchomiony na prawdziwym MiSTerze.**

| Część | Stan |
|---|---|
| Procesor z arytmetyką zmiennoprzecinkową (AWP) | w symulacji przechodzą 292 z 296 programów testowych em400, które ta maszyna może wykonać, w tym fabryczne testy procesora TP, TPZ i T8K. Cztery, które nie przechodzą, to przypadki zaokrągleń dodawania i odejmowania zmiennoprzecinkowego. Kolejnych 79 wymaga sprzętu, którego tu nie ma ([szczegóły](docs/TESTS.pl.md)). |
| Pamięć | 64 k słów (dwa moduły Elwro po 32 k), mapę stron ustawia program |
| Kanał znakowy 15 | sterownik terminala UZ-DAT (urządzenie 4 albo 0), sterownik UZ-FX z czterema stacjami dyskietek 8" SP45DE (urządzenie 2); przechodzi wszystkie 20 testów em400 dla nich |
| Terminal | 80x25 znaków na HDMI/VGA, klawiatura PC |
| Pulpit techniczny | lampki i klucze na ekranie, obsługa z klawiatury |
| Start z dyskietki | fabryczna dyskietka testowa (TP/T8K) startuje w symulacji |
| Kompilacja Quartusem | kompiluje się dla DE10-Nano, wymagania czasowe spełnione |
| System operacyjny CROOK-5 | jeszcze nie: jego obraz dysku wymaga procesora peryferyjnego MULTIX z dyskiem Winchester, którego ten rdzeń nie ma |

## Instalacja

Skopiuj `MERA400_RRRRMMDD.rbf` (z [Releases](../../releases) albo własnej kompilacji) do folderu `_Computer`
na karcie SD MiSTera. Programy i obrazy dyskietek włóż do `games/MERA400`.

## Obsługa

Górna część ekranu to terminal operatora. Pod nim jest pulpit techniczny: lampki danych (szyna W), klucze
danych, lampki stanu i przełącznik rejestrów.

| Klawisz | Działanie |
|---|---|
| F1 | klawiatura na pulpit i z powrotem na terminal |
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

Gdy klawiatura jest na pulpicie (F1): `0`-`9`, `A`-`F` wpisują cyfrę szesnastkową na klucze danych, Backspace
je zeruje, strzałki obracają przełącznik rejestrów, `K` włącza i wyłącza zegar (CLOCK), `N` to STOP\*N.

Na terminalu Caps Lock jest na początku włączony (większość programów MERY-400 oczekuje wielkich liter),
Ctrl z literą wysyła znak sterujący, Delete wysyła DEL.

Menu (F12):

- **Floppy 0-3**: surowe obrazy dyskietek 8", 256 256 bajtów (77 ścieżek po 26 sektorów po 128 bajtów).
- **Boot from floppy 0**: robi to, co robił operator: CLEAR, rozkaz czytania dyskietki do IC, BIN, potem
  IC = 0 i START.
- **Load program**: plik `.bin` trafia do pamięci od adresu 0 (dwa bajty na słowo, starszy pierwszy: wyjście
  "raw" asemblera emas) i jest uruchamiany.
- **Terminal device**: 15:4 (jak w CROOK-5 i em400) albo 15:0 (jak w niektórych małych programach).
- **Speed** (szybkość): Fastest (około 5 razy szybciej niż oryginał) albo Original (blisko prawdziwej maszyny:
  około 2,6 µs na prosty rozkaz).
- **Timer after reset** (zegar po zerowaniu), **Terminal speed** (szybkość terminala), **Screen colour**
  (kolor ekranu).

`software/hello.bin` to pierwszy program na próbę: wita się i powtarza to, co piszesz.

## Programy

- [mera400.pl](https://mera400.pl) ma dokumentację oraz dyskietkę z testami procesora i pamięci
  [tp-t8k.img](https://mera400.pl/img/tp-t8k.img).
- [emas](https://github.com/jakubfi/emas) to asembler dla MERY-400; `software/hello.asm` pokazuje, jak
  program rozmawia z terminalem.

W tym repozytorium nie ma oprogramowania MERY-400, poza przykładem w `software/`.

## Foldery

| Folder | Zawartość |
|---|---|
| `rtl/` | rdzeń (SystemVerilog) |
| `rtl/mera400f/` | procesor Jakuba Filipowicza, z wypisanymi [zmianami](rtl/mera400f/README.md) |
| `sys/` | rama MiSTera |
| `sim/` | symulacja w C++ (Verilator) i program uruchamiający testy |
| `software/` | przykładowy program |
| `tools/` | skrypt kompilacji, generatory czcionki i obrazu pulpitu |
| `docs/` | [testy](docs/TESTS.pl.md), [sprzęt](docs/HARDWARE.pl.md) |
| `zrodla/` | cudze źródła, pobierane przez `tools/get_sources.sh`, poza repozytorium |

## Kompilacja i testy

- `tools/compile.sh` kompiluje rdzeń w Dockerze (obraz `theypsilon/quartus-lite-c5:17.0.2`) i zostawia
  `build/MERA400_RRRRMMDD.rbf`.
- `tools/get_sources.sh` pobiera testy em400 i buduje asembler emas.
- `make -C sim obj_cpu/test_cpu && sim/run_tests.py` uruchamia programy testowe em400 na symulowanej maszynie.
- `make -C sim obj_sys/test_sys`, a potem z głównego folderu
  `sim/obj_sys/test_sys -bin software/hello.bin -ms 150 -type "Hello" -ms 30 -shot screen.ppm`
  uruchamia całą maszynę z terminalem i klawiaturą i zapisuje ekran.
- `sim/compare_em400.py em400 software/hello.bin "tekst"` uruchamia program w emulatorze
  [em400](https://github.com/jakubfi/em400) i w symulowanym rdzeniu, wpisuje w obu ten sam tekst i porównuje
  to, co wypisują.

## Licencja i podziękowania

GNU GPL w wersji 2 lub późniejszej dla plików tego projektu; `rtl/mera400f/` ma GPL w wersji 2; rama MiSTera
w `sys/` ma własne noty.

- Procesor: [mera400f](https://github.com/jakubfi/mera400f), Jakub Filipowicz.
- Sterowniki wejścia-wyjścia zachowują się tak jak w emulatorze [em400](https://github.com/jakubfi/em400),
  też Jakuba Filipowicza, i są sprawdzane jego testami.
- Czcionka: Terminus Font, SIL Open Font License 1.1.
- Rama MiSTera: projekt MiSTer.
