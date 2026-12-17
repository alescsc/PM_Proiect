# Microsistem cu microprocesor 8086

Proiect la disciplina Proiectarea cu Microprocesoare (PM), UPT.

## Descriere
Microsistem bazat pe 8086, cu memorie, interfețe serială și paralelă,
tastatură și afișare. Schema este realizată în EasyEDA, iar programele
sunt scrise în limbaj de asamblare.

## Hardware
- CPU 8086 cu generator de ceas 8284
- 128 KB EPROM (2 x 27C512), de la adresa E0000H
- 64 KB SRAM (2 x 62256), de la adresa 00000H
- Interfață serială 8251 + MAX232, conector DB9
  (05D0H-05D2H sau 07D0H-07D2H, selectabil din S1)
- Interfață paralelă 8255, conector DB25
  (0A50H-0A56H sau 0B50H-0B56H, selectabil din S2)
- Tastatură cu 12 taste
- 14 LED-uri
- 6 afișaje cu 7 segmente
- LCD 2x16 (doar partea hardware)

## Software
Codul se află în `cod/main.asm` și conține rutine pentru:
- programarea circuitelor 8251 și 8255
- transmisia și recepția unui caracter pe serială
- transmisia unui caracter pe paralelă
- scanarea tastaturii
- aprinderea și stingerea LED-urilor
- afișarea unui caracter hexazecimal pe 7 segmente

Programul principal scanează tastatura:
- o cifră este afișată pe primul digit, semnalată pe LED și trimisă pe serială
- tasta `*` trimite ultima cifră pe paralelă
- tasta `#` stinge LED-ul

## Structura repo-ului
- `scheme/` - schema electrică (proiect EasyEDA și PDF)
- `cod/` - sursele în asamblare
- `documentatie/` - dosarul proiectului

## Asamblare
Se folosește TASM (extensia MASM/TASM din Visual Studio Code).