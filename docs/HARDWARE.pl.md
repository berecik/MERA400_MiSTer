# Sprzęt w rdzeniu

[English version](HARDWARE.md)

## Maszyna

| Część | W rdzeniu | Plik |
|---|---|---|
| Procesor z AWP (arytmetyka zmiennoprzecinkowa) | mera400f, logika bez zmian | `rtl/mera400f/` |
| Logika pulpitu, zegar | mera400f (`pk.v`, `timer.v`) | `rtl/mera400f/` |
| Interfejs (szyna) | jeden procesor i jeden kanał zajmują szynę na zmianę | `rtl/mera400.sv` |
| Pamięć | 2 moduły typu Elwro po 32 k słów w blokowej pamięci FPGA | `rtl/mem.sv` |
| Kanał znakowy, numer 15 | rozkazy kanału, przerwania po jednym | `rtl/cchar.sv` |
| UZ-DAT z terminalem, urządzenie 4 (albo 0) | linia półdupleksowa, 2 ms na zmianę kierunku | `rtl/uzdat.sv` |
| UZ-FX z SP45DE, urządzenie 2 | 4 stacje dyskietek 8" | `rtl/uzfx.sv`, `rtl/floppy_sd.sv` |
| Terminal | 80x25, 640x480 przy 60 Hz | `rtl/terminal.sv` |
| Klawiatura | klawiatura PC na znaki i klucze pulpitu | `rtl/keyboard.sv` |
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

- Procesorów peryferyjnych MULTIX i PLIX, dysków Winchester i MERA 9425, taśmy: dlatego nie ma jeszcze CROOK-5.
- Pamięci MEGA i zmian procesora MX-16.
- Drugiego procesora.
- Przerwania od błędu parzystości pamięci i zaniku zasilania nigdy nie występują.
