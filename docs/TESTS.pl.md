# Testy

[English version](TESTS.md)

Wszystko poniżej zrobiono w symulacji (Verilator 5.054). **Nic nie było jeszcze sprawdzane na prawdziwym
MiSTerze.**

## Programy testowe em400

Emulator [em400](https://github.com/jakubfi/em400) ma 375 małych programów (`tests/functional`, wersja
z 2026-11-20), które kończą się rozkazem `HLT 077`, gdy maszyna zachowuje się zgodnie z oczekiwaniem, i podają,
co mają zawierać rejestry i pamięć. `sim/run_tests.py` asembluje każdy z nich emasem, uruchamia na symulowanym
rdzeniu (procesor, pamięć, kanał znakowy z terminalem i dyskietkami) tak, jak robi to program testujący em400
(CLEAR, załadowanie od adresu 0, START), i sprawdza te same warunki.

Wynik z 2026-12-26: **292 przeszły, 4 nie przeszły, 79 nie uruchomiono.**

Wśród tych, które przechodzą, są testy fabryczne, zdeasemblowane przez autora em400: TP (procesor), TPZ
(procesor z przerwaniami) i T8K (pamięć), 4 testy sterownika terminala UZ-DAT i 16 testów sterownika dyskietek
UZ-FX.

### Cztery, które nie przechodzą

`awp/af-align-round`, `awp/sf-align-round`, `awp/sf-borrow`, `awp/sf-round-pow2`: dodawanie i odejmowanie
zmiennoprzecinkowe liczb o odległych cechach. Sprawdzają, co dzieje się z bitami mniejszej liczby, które
wypadają przy wyrównywaniu: zaokrąglenie wyniku i znacznik C. Procesor w tym rdzeniu (mera400f, z 2018 roku)
daje wynik różniący się ostatnim bitem mantysy albo znacznikiem C od tego, czego oczekują testy; testy dodano
do em400 w listopadzie 2026 razem z poprawkami jego arytmetyki, "by zgadzała się ze sprzętem". Pozostałe 64
testów zmiennoprzecinkowych, które się tu wykonują, przechodzi. Nie sprawdzano tutaj, które z dwojga jest
zgodne z prawdziwą maszyną, a procesor został taki, jak napisał go autor.

### 79, których nie uruchomiono

| Testy | Dlaczego |
|---|---|
| 35 | wymagają procesora peryferyjnego MULTIX albo dysku Winchester |
| 14 | wymaga pamięci MEGA (niektóre także MX-16 albo testera wejścia-wyjścia) |
| 8 | wymagają zmian procesora MX-16 |
| 9 | wymaga testera wejścia-wyjścia z em400 |
| 6 | wymaga zegara czasu rzeczywistego w kanale znakowym |
| 2 | są dla maszyny bez arytmometru zmiennoprzecinkowego |
| 2 | wymagają innych opcji procesora (IN/OU niedozwolone dla użytkownika; bez zatrzymania przy braku pamięci) |
| 2 | wymagają innego układu pamięci (jedna strona systemowa; bez pamięci użytkowej) |
| 1 | wymaga polecenia emulatora (ręczne ustawienie przerwania) |

## Cała maszyna

`sim/obj_sys/test_sys` uruchamia maszynę z terminalem, klawiaturą i pulpitem z prawdziwą częstotliwością
zegara, podaje jej kody klawiszy PS/2 i zapisuje obraz. Sprawdzono w ten sposób:

- `software/hello.bin` załadowany przez port programu: powitanie, znak zachęty, echo pisanego tekstu;
- ten sam program w em400 1.0.1 (`sim/compare_em400.py`): oba wypisują te same bajty;
- program echo ze zbioru mera400-asm na urządzeniu 15:0;
- klucze pulpitu z klawiatury: cyfry szesnastkowe na klucze danych, przełącznik rejestrów, F1;
- "Boot from floppy 0" z fabryczną dyskietką testową `tp-t8k.img`: 189 sektorów trafia do pamięci przez BIN,
  program startuje i wykonuje swoją pętlę testów.

Nie sprawdzono: strony karty SD w obsłudze dyskietek (`rtl/floppy_sd.sv`) i ramy MiSTera, które działają tylko
na prawdziwym sprzęcie; zapisu na dyskietki poza testami em400; dźwięku.

## Quartus

Quartus 17.0.2, DE10-Nano. Liczby z ostatniej kompilacji są w opisie wydania.
