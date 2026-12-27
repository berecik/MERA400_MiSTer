# Sprzęt w rdzeniu

[English version](HARDWARE.md)

## Maszyna

| Część | W rdzeniu | Plik |
|---|---|---|
| Procesor z AWP (arytmetyka zmiennoprzecinkowa) | mera400f, logika bez zmian | `rtl/mera400f/` |
| Logika pulpitu, zegar | mera400f (`pk.v`, `timer.v`) | `rtl/mera400f/` |
| Zmiany procesora MX-16 (menu: Machine) | według em400, patrz `rtl/mera400f/README.md` | `rtl/mera400f/` |
| Interfejs (szyna) | procesor, kanał znakowy i MULTIX zajmują szynę na zmianę | `rtl/mera400.sv` |
| Pamięć | 2 moduły typu Elwro po 32 k słów i 2 moduły MEGA po 64 k słów w blokowej pamięci FPGA, PROM pamięci MEGA | `rtl/mem.sv` |
| MULTIX, kanał 1 (tylko MX-16) | procesor PicoRV32 z 16 kB pamięci i programem w C | `rtl/multix.sv`, `firmware/` |
| Dysk Winchester, linia 28 MULTIX-a | 615 x 4 x 16 sektorów po 512 bajtów w pliku obrazu | `rtl/multix.sv` |
| Kanał znakowy, numer 15 | rozkazy kanału, przerwania po jednym | `rtl/cchar.sv` |
| UZ-DAT z terminalem, urządzenie 4 (albo 0) | linia półdupleksowa, 2 ms na zmianę kierunku | `rtl/uzdat.sv` |
| Zegar czasu rzeczywistego MECLO-400, urządzenie 0 | miesiąc, dzień, godzina, minuta, sekunda, ustawiane z MiSTera; przerwanie 2 Hz; 256-bajtowy PROM pochodzi z `boot.rom` | `rtl/meclo.sv` |
| UZ-FX z SP45DE, urządzenie 2 (w MX-16 urządzenie 6) | 4 stacje dyskietek 8" | `rtl/uzfx.sv`, `rtl/floppy_sd.sv` |
| Terminal | 80x24 z 200 wierszami pamiętanymi do przewijania, obraz pulpitu i monitor pamięci, 640x480 przy 60 Hz | `rtl/terminal.sv` |
| Klawiatura | klawiatura PC na znaki i klucze pulpitu (F1 albo Alt), przewijanie klawiszami Page Up, Page Down i kółkiem myszy | `rtl/keyboard.sv` |
| Echo lokalne (menu) | wpisane znaki trafiają na ekran między wypisywanymi | `rtl/echo.sv` |
| Sekwencje kluczy pulpitu | zerowanie, ładowanie programu, start z dyskietki | `rtl/panel_seq.sv` |

Wszystko pracuje na jednym zegarze 50 MHz. Opcje procesora są takie jak w domyślnej maszynie emulatora em400:
IN i OU są dozwolone w programach użytkowych, procesor zatrzymuje się, gdy system operacyjny sięga do pamięci,
której nie ma, okres zegara to 10 ms.

## Szybkość

Prosty rozkaz trwa około 24 taktów, 0,47 µs: około 5 razy szybciej niż w prawdziwej maszynie (2,6 µs).
Przy **Speed: Original** pamięć odpowiada 105 taktów później i prosty rozkaz trwa około 2,6 µs. Rozkazy, które
sięgają do pamięci więcej niż raz, są wtedy wolniejsze niż w prawdziwej maszynie (o około jedną piątą na każdy
dodatkowy dostęp), więc jest to szybkość bliska oryginalnej, nie równa.

## Pamięć

Każda ramka 4 k słów ma rejestr ze stroną (numer bloku i strony), na którą odpowiada. Zapisuje go `OU r, n`
z ustawionym bitem 15 w `n`: `r` zawiera stronę w bitach 0-3 i blok w bitach 12-15; `n` zawiera ramkę
w bitach 8-10 i moduł w bitach 11-14. Ramki 0 i 1 modułu 0 są na stałe stronami 0 i 1 bloku 0. CLEAR i rozkaz
MCL odbierają wszystkie pozostałe strony. Pamięć nie jest zerowana przy zerowaniu maszyny.

### Pamięć MEGA (MX-16)

`OU r, n` z ustawionymi bitami 15 i 6 w `n` konfiguruje pamięć MEGA, tak jak w em400: strona i blok w `r`
jak wyżej, ramka (0-15) w bitach 7-10 `n`, moduł w bitach 11-14, a w bitach 0-5 znaczniki: zwolnij stronę,
pokaż albo ukryj PROM, koniec przydziału. Moduły mają numery 15 i 14. PROM (4096 słów, z pliku `boot.rom`)
jest stroną 15 bloku 0, dopóki program go nie ukryje; pokazuje go z powrotem tylko CLEAR na pulpicie. Stronę,
na którą odpowiada i moduł Elwro, i moduł MEGA, obsługuje Elwro. Jako MX-16 maszyna ma jeden moduł Elwro,
jako MERA-400 dwa i nie ma pamięci MEGA.

## MULTIX

Prawdziwy MULTIX to procesor peryferyjny z własnym programem w pamięci stałej. Tutaj procesor PicoRV32
(RV32I) wykonuje program napisany w C (`firmware/multix.c`, około 4 kB), który zachowuje się jak MULTIX
w em400: rozkaz konfiguracji ze sprawdzeniami, kolejka przerwań, dołączanie i odłączanie linii, status,
transmisja, przerwanie transmisji oraz protokół dysku Winchester (czytanie, zapis, formatowanie,
parkowanie). Rozkazy kanału, które muszą odpowiedzieć od razu (zerowanie, specyfikacja przerwania, test
istnienia), są w logice; pozostałe trafiają do programu przez kolejkę na 16 rozkazów. Program czyta
i zapisuje pamięć maszyny, przejmując szynę. Linie inne niż Winchester można skonfigurować, ale nie mają
urządzeń: transmisja na linii dyskietki kończy się błędem "brak dysku", na linii terminala "koniec
transmisji". Inicjalizacja po zerowaniu trwa 0,7 s, jak w em400.

## Adresy wejścia-wyjścia

Argument `n` rozkazów IN i OU: rozkaz w bitach 0-5, urządzenie w bitach 8-10, kanał w bitach 11-14, bit 15 = 0.
Urządzenie, którego nie ma, nie odpowiada, a procesor po 10 µs zapala ALARM.

## Terminal

Zwykły dalekopis ekranowy: znaki drukowalne, CR, LF, BS, TAB, FF (czyści ekran) i BEL. Bit 7 znaku (parzystość)
jest pomijany. Na końcu wiersza kursor przechodzi do następnego.

## Dyskietki

Obraz ma 256 256 bajtów: 77 ścieżek x 26 sektorów x 128 bajtów, jedna strona, najpierw sektor 1 ścieżki 0.
To format emulatora em400. Sektory są czytane i zapisywane na karcie SD w miarę używania.

Program startowy jest na ścieżce 1 od sektora 1, w formacie wczytywania binarnego: trzy bajty na słowo,
z danymi w młodszych 4, 6 i 6 bitach; bit 6 oznacza bajt, który się liczy, a bity 6 i 4 razem w pierwszym bajcie słowa oznaczają koniec.

## Czego brakuje

- Urządzeń na pozostałych liniach MULTIX-a (terminali, dyskietek, drukarek), procesora peryferyjnego PLIX,
  dysków MERA 9425, taśmy.
- Więcej niż 2 modułów MEGA (z nimi blokowa pamięć FPGA jest pełna).
- Drugiego procesora.
- Przerwania od błędu parzystości pamięci i zaniku zasilania nigdy nie występują.
