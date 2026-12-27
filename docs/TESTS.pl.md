# Testy

[English version](TESTS.md)

Prawie wszystko poniżej zrobiono w symulacji (Verilator 5.054). Jedyne sprawdzenie na prawdziwym MiSTerze
jest w ostatnim rozdziale.

## Programy testowe em400

Emulator [em400](https://github.com/jakubfi/em400) ma 375 małych programów (`tests/functional`, wersja
z 2026-11-20), które kończą się rozkazem `HLT 077`, gdy maszyna zachowuje się zgodnie z oczekiwaniem, i podają,
co mają zawierać rejestry i pamięć. `sim/run_tests.py` asembluje każdy z nich emasem, uruchamia na symulowanym
rdzeniu (procesor, pamięć, kanał znakowy z terminalem i dyskietkami) tak, jak robi to program testujący em400
(CLEAR, załadowanie od adresu 0, START), i sprawdza te same warunki.

Wynik z 2026-12-27: **353 przeszło, 5 nie przeszło, 17 nie uruchomiono.**

Wśród tych, które przechodzą, są testy fabryczne, zdeasemblowane przez autora em400: TP (procesor), TPZ
(procesor z przerwaniami) i T8K (pamięć), 4 testy sterownika terminala UZ-DAT, 16 testów sterownika dyskietek
UZ-FX, 6 testów zegara czasu rzeczywistego MECLO, 7 testów pamięci MEGA, które nie wymagają testera wejścia-wyjścia, 9 z 10 testów zmian procesora MX-16
oraz wszystkie 35 testów MULTIX-a i dysku Winchester.

Symulator jest budowany z opcją `--public-flat-rw`. Bez niej Verilator inaczej porządkuje pętle sprzężeń
procesora odtworzonego z bramek, działa cztery razy szybciej, a część testów zmiennoprzecinkowych wtedy nie
przechodzi albo się nie ustala, więc taka wersja nie jest używana.

### Pięć, które nie przechodzi

`awp/af-align-round`, `awp/sf-align-round`, `awp/sf-borrow`, `awp/sf-round-pow2`: dodawanie i odejmowanie
zmiennoprzecinkowe liczb o odległych cechach. Sprawdzają, co dzieje się z bitami mniejszej liczby, które
wypadają przy wyrównywaniu: zaokrąglenie wyniku i znacznik C. Procesor w tym rdzeniu (mera400f, z 2018 roku)
daje wynik różniący się ostatnim bitem mantysy albo znacznikiem C od tego, czego oczekują testy; testy dodano
do em400 w listopadzie 2026 razem z poprawkami jego arytmetyki, "by zgadzała się ze sprzętem". Pozostałe 64
testów zmiennoprzecinkowych, które się tu wykonują, przechodzi. Nie sprawdzano tutaj, które z dwojga jest
zgodne z prawdziwą maszyną, a procesor został taki, jak napisał go autor.

`mod/zc17-user`: program testowy ustawia wskaźnik stosu na 0x5D, więc drugi rozkaz EXL zapisuje cztery słowa
zachowanego stanu na wektorze EXL pod adresem 0x60. em400 czyta wektor przed zapisem na stos, procesor
odtworzony z bramek po zapisie, bierze nadpisany wektor i nigdy nie dochodzi do końca. To, czego test dotyczy
(17-bitowe adresy bajtów w trybie użytkownika tylko przy BS = 0), daje w obu przebiegach oczekiwane wartości.

### 17, których nie uruchomiono

| Testy | Dlaczego |
|---|---|
| 10 | wymaga testera wejścia-wyjścia z em400 (jeden z nich także pamięci MEGA) |
| 2 | są dla maszyny bez arytmometru zmiennoprzecinkowego |
| 2 | wymagają innych opcji procesora (IN/OU niedozwolone dla użytkownika; bez zatrzymania przy braku pamięci) |
| 2 | wymagają innego układu pamięci (jedna strona systemowa; bez pamięci użytkowej) |
| 1 | wymaga polecenia emulatora (ręczne ustawienie przerwania) |

Testy pamięci MEGA i MULTIX-a wykonują się na symulowanej maszynie z 4 modułami Elwro i 16 modułami MEGA,
jak w konfiguracjach testowych em400; FPGA ma 2 i 2.

## CROOK-5

`sim/obj_mx/test_cpu` to maszyna taka jak w FPGA (50 MHz, 2 moduły Elwro i 2 moduły MEGA, MULTIX z czasem
rozruchu skróconym z 0,7 s do 30 ms) z modelem obrazu dysku Winchester i terminalem, który pisze, gdy maszyna
przez chwilę milczy. Uruchomioną jako MX-16 (IC = F000, PROM pamięci MEGA, zegar włączony) z obrazem dysku
`crook5-p8f-1.1.1.img` z mera400.pl porównano z em400 1.0.1 z tym samym obrazem i tymi samymi odpowiedziami:

| Wpisane | Wypisane przez oba |
|---|---|
| | `SET TIME ,PLEASE : ` |
| `12 00` | `1992 JAN  1  ? ` |
| Enter | `< INI-22F >`, `I'M CROOK-5 AND WHO ARE YOU ? ` |
| `BOSS` | `OSL-45Q     (CROOK-5 MP8/15)` i znak zachęty `` ` `` |
| `DIR` | znak zachęty `` ` `` |

Oba odrzucają też `12.00.00`, `12:00:00`, `1200` i pusty wiersz jako godzinę i pytają ponownie. Znak wpisany
0,1 s po znaku zachęty zginął w symulowanej maszynie (odpowiedzią było `WRONG COMMAND`); przy 0,4 s między
znakami, jak w przebiegu em400, nie zginął. Niczego więcej w CROOK-5 nie próbowano: nie uruchamiano programów
i nie zapisywano plików.

## Cała maszyna

`sim/obj_sys/test_sys` uruchamia maszynę z terminalem, klawiaturą i pulpitem z prawdziwą częstotliwością
zegara, podaje jej kody klawiszy PS/2 i zapisuje obraz. Sprawdzono w ten sposób:

- `software/hello.bin` załadowany przez port programu: powitanie, znak zachęty, echo pisanego tekstu;
- ten sam program w em400 1.0.1 (`sim/compare_em400.py`): oba wypisują te same bajty;
- program echo ze zbioru mera400-asm na urządzeniu 15:0;
- klucze pulpitu z klawiatury: klucze danych pojedynczo (także z Altem podczas pisania), przełącznik rejestrów, F1; Page Up, Page Down i kółko myszy przewijają tekst;
- "Boot from floppy 0" z fabryczną dyskietką testową `tp-t8k.img`: 189 sektorów trafia do pamięci przez BIN,
  program jest w pamięci od adresu 0 i działa. Tak samo po tym, jak działał `hello.bin`, i z obrazem
  czytanym przez stronę karty SD (`rtl/floppy_sd.sv`, opcja `-sdfloppy`) przy 0,04 ms i 10 ms na blok;
- `hello.bin` załadowany drugi raz, gdy już działa, startuje od nowa;
- mały pulpit podczas pisania i duży po F1 albo z Altem; monitor pamięci pokazuje pierwsze słowa załadowanego
  programu i przechodzi pod adres wzięty z kluczy danych;
- `software/awptest.bin` wypisuje `ok` przy każdym rozkazie AWP i przy sześciu pod rząd;
- BASIC pod CROOK-5 (`sim/obj_mx/test_cpu` z `-type`): numerowany wiersz wpisany w BASIC-u zawieszał procesor
  przed zmianą w `fps.v`; `-tracekey` wypisuje rozkazy wykonane od podanego wpisanego znaku.

Jako MX-16 (`-mx16 boot.rom obraz`), z czasem rozruchu MULTIX-a takim jak w FPGA: sekwencja pulpitu wpisuje
adres PROM-u do IC, włącza zegar i startuje; CROOK-5 ładuje się z obrazu dysku Winchester; `12 00`, Enter
i `BOSS` wpisane jako klawisze PS/2 po każdym pytaniu doprowadzają do znaku zachęty. Z włączonym echem lokalnym
wpisany tekst jest na ekranie:

![CROOK-5 na symulowanej maszynie](img/crook5.png)

W pierwszej próbie klawisze były wpisane 1,5 s po starcie, zanim pojawiło się pierwsze pytanie, i ta odpowiedź
zginęła.

Nie sprawdzono w symulacji: zapisu na dyskietki przez stronę karty SD, strony karty SD dysku Winchester,
ładowania `boot.rom` i ramy MiSTera, które działają tylko na prawdziwym sprzęcie; zapisu na dyskietki i na
dysk Winchester poza testami em400; dźwięku.

## Quartus

Quartus 17.0.2, DE10-Nano. Najnowsza kompilacja: 11 888 ALM (28 %), 3 925 787 bitów pamięci blokowej
(69 %), wymagania czasowe spełnione (najgorszy zapas setup +0,40 ns, hold +0,25 ns). Wersja z 3 modułami MEGA nie
zmieściła się: 16-bitowe słowo zajmuje tylko 8 z 10 kbit bloku pamięci.

## Na prawdziwym MiSTerze

Zrobione 2026-12-27 na DE10-Nano. `boot.rom`, obraz CROOK-5, `hello.bin` i `tp-t8k.img` były
w `games/MERA400`; klawisze wpisywał skrypt przez wirtualną klawiaturę na MiSTerze.

Wszystko z wydaną kompilacją `MERA400_20261227.rbf`, poza miejscami, gdzie wymieniono inną.

MX-16:

- Po ustawieniu Machine na MX-16 i podłączeniu obrazu jako Winchester maszyna wystartowała z PROM-u,
  a CROOK-5 zapytał o czas.
- Z włączonym Local echo `12 00`, Enter, `BOSS` i `DIR` dały ten sam ekran co w symulacji.

![CROOK-5 na prawdziwym MiSTerze](img/crook5-mister.png)

MERA-400:

- `hello.bin` załadowany z menu przywitał się i powtarzał wpisany tekst.
- Z `tp-t8k.img` jako Floppy 0 polecenie "Boot from floppy 0" załadowało fabryczny program testowy, gdy
  działał `hello.bin`: program działa (lampka RUN świeci, lampki IC się zmieniają), a `hello.bin` nie
  wystartował ponownie. Nie sprawdzano, co zgłasza sam program testowy.
- `get_mera400_files.sh` utworzył `boot.rom` i pobrał obraz CROOK-5 na MiSTerze; `boot.rom` był tym samym
  plikiem co utworzony na PC.

![Dyskietka testowa na prawdziwym MiSTerze](img/floppy-mister.png)

Ten test znalazł błąd: wcześniejsza kompilacja z tego samego dnia ładowała dyskietkę pod zły adres, gdy wcześniej działał jakiś
program, bo sekwencja startu liczyła na to, że CLEAR zeruje rejestr AR. Sekwencja sama ustawia teraz AR,
a symulacja robi ten sam test.

Zapis:

- Dyskietka: `software/floptest.bin` zapisuje pierwszy i ostatni sektor ścieżek 0 i 76 na Floppy 0, czyta je
  z powrotem i wypisał `FLOPPY WRITE OK`. Plik obrazu pobrany z karty SD jest co do bajta taki sam jak ten,
  który z tego samego programu robi symulacja (`-sdfloppy`, `-savefloppy`): zmienione 4 sektory, reszta
  nietknięta.
- Winchester: w CROOK-5 polecenia `COPY,STAT.BIN,MTEST`, `PER,MTEST` i `LIF,MTEST` kopiują zbiór o 69 blokach
  i go utrwalają; ekran jest taki sam jak w em400. Obraz pobrany z karty SD różni się od oryginału w tych
  samych 54 sektorach co obraz, który po tych samych poleceniach zostawia em400; 51 z nich jest identycznych,
  a pozostałe 3 różnią się 4 bajtami, w których jest czas. Po ponownym starcie `LIF,MTEST` nadal pokazuje
  zbiór.

![Zbiór skopiowany w CROOK-5 na prawdziwym MiSTerze](img/crook5-copy-mister.png)

CROOK-5 z dyskietką w stacji. Z kompilacją `MERA400_20261227.rbf` CROOK-5 nie startował, gdy we Floppy 0
był obraz: raz zatrzymał się po pytaniu o czas (lampka ALARM), a raz przed jakimkolwiek tekstem. Dziennik
wejścia-wyjścia em400 pokazuje przyczynę: ten CROOK-5 wysyła rozkazy czytania do urządzeń 15:4, 15:2 i 15:3,
swoich terminali. Sterownik dyskietek był urządzeniem 15:2, więc z dyskietką w stacji odpowiadał, a jego
bajty były brane za wpisany tekst. Od `MERA400_20261228.rbf` sterownik dyskietek jest w MX-16 urządzeniem
15:6 (w MERA-400 nadal 15:2). Z tą kompilacją i obrazem we Floppy 0 CROOK-5 wystartował, `TM` i `LIF,MTEST`
działały; w maszynie MERA-400 `floptest.bin` i start z dyskietki działały jak wcześniej. W symulacji CROOK-5
z dyskietką w stacji na 15:6 też startuje i odpowiada na `TM`.

![CROOK-5 z obrazem we Floppy 0 na prawdziwym MiSTerze](img/crook5-floppy-mister.png)

Programy CROOK-5, z `MERA400_20261228.rbf`: `HELP` (ze skorowidzem), `LIST,COPL.MAC`, `PINF` (wszystkie
liczniki błędów 0), `USR`, `TM`, `CHD` i `CHD,D` (czytają w całości oba obszary dysku), edytor `EXM,COPL.MAC`
(`L`, `Q`), `MTC` i `CEMMA` dały te same ekrany co em400 1.0.1 po tych samych zleceniach. BASIC nie:
przyjmował polecenia bez liczb (`LIST`, `BYE`) i stawał na pierwszym wierszu programu, a procesora nie dało
się zatrzymać z pulpitu. Symulacja pokazała to samo i miejsce: BASIC wykonuje NRF, a zaraz potem AF, a rozkaz
AWP następujący bezpośrednio po innym rozkazie AWP nigdy się nie kończył (patrz `rtl/mera400f/README.md`).
Żaden test em400 nie ma dwóch rozkazów AWP pod rząd. Po poprawce, w `MERA400_20261229.rbf`, BASIC przyjął
program z czterech wierszy, wylistował go i wykonał z tym samym wynikiem co em400, a `software/awptest.bin`,
który wykonuje każdy rozkaz AWP i sześć pod rząd, wypisał `ok` przy wszystkich. Testy em400 dają po
poprawce ten sam wynik co przed nią.

![BASIC pod CROOK-5 na prawdziwym MiSTerze](img/crook5-basic-mister.png)

Klawiatura i pulpit, z `MERA400_20261229.rbf`: Alt z `Q`, `K`, `D` przełączył klucze danych 0, 15 i 10,
a terminal nie dostał żadnego znaku; F1 pokazał duży pulpit z listą klawiszy i monitorem pamięci, który
pokazywał pamięć pracującego CROOK-5; `M` wziął adres z kluczy danych, a Backspace je opuścił; Page Up,
Page Down i kółko myszy (obracane skryptem) przewijały tekst wstecz i w przód.

![Pulpit z klawiszami i monitorem pamięci na prawdziwym MiSTerze](img/panel-monitor-mister.png)

EDIT, FORMA i FORTRAN, z `MERA400_20261229.rbf`, każdy porównany z em400, w którym wpisano to samo:

- samo `FORCOM` odpowiedziało `THE NAME OF SOURCE FILE IS MISSING`; `FORCOM COPL.MAC,XB` (plik, który nie
  jest FORTRAN-em) wypisało `#COMPILATION BY XFOR-VF37/A`, `THERE WERE ERRORS IN YOUR FORTRAN PROGRAM`,
  `VAL=0734   WHE=-1   CON=LA` i `UNKNOWN FILE 0007703`.
- `EDIT,COPL.MAC,XX` odpowiedziało `EDIT   DELETED 0000475`; `EDIT` wypisało `EDIT 30G` i znak zachęty `:`,
  a `A` dało tam `ERROR COMMAND    1:A`.
- `FORMA` zapytała o obszar dysku oraz adres początku i końca; po trzech pustych odpowiedziach wypisała
  `Sprawdzenie czytelnosci dysku.`, przeczytała dysk do `0023120` i wróciła do znaku zachęty. Samego
  formatowania nie próbowano.
- Pięciowierszowy program w FORTRAN-ie wpisano w edytorze (`EXM,FT`, tekst zakończony Ctrl+T, `W`, `Q`):
  `LIST,FT` go pokazało, `LIF,FT` pokazało nowy plik `FT.CHR` o długości 1 sektora, a `FORCOM FT,FB,FL` dało
  raport o błędach kompilatora z `VAL=04`.

Kompilator odrzuca każdy program także w em400, nawet samo `STOP` i `END`, i nie zapisuje listingu, więc na
żadnej z maszyn nie skompilowano i nie uruchomiono programu w FORTRAN-ie.

![FORCOM i EDIT na prawdziwym MiSTerze](img/crook5-fortran-edit-mister.png)
![Program wpisany w EXM, zapisany i skompilowany na prawdziwym MiSTerze](img/crook5-exm-fortran-mister.png)

Echo lokalne i zegar czasu rzeczywistego, z `MERA400_20261230.rbf`: po zmianie w menu tylko maszyny i obrazu
dysku tekst wpisywany w CROOK-5 był na ekranie. `get_mera400_files.sh` zastąpił `boot.rom` o długości
8192 bajtów plikiem o długości 8448 bajtów; CROOK-5 wystartował wtedy bez pytań o czas, a `TM` pokazało datę
i godzinę MiSTera (`1992 DEC 27   19:59:16` o 19:59, zegar nie ma roku); 110 sekund później `TM` pokazało
`20:1:5`, gdy MiSTer miał 20:01:08, a różnica to czas wpisywania przez skrypt. Z Real-time clock: Off i po
restarcie CROOK-5 znów zapytał `SET TIME ,PLEASE :`.

![CROOK-5 z datą i godziną MiSTera](img/crook5-clock-mister.png)

Nie sprawdzono na MiSTerze: formatowania dysku programem FORMA, skompilowanego programu w FORTRAN-ie,
prawdziwej klawiatury i myszy PS/2 lub USB, analogowego wyjścia obrazu, zegara na MiSTerze bez płytki RTC
i bez sieci.
