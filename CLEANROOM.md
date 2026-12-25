# Clean-room rules

1. Never read the original source code, and never disassemble or decompile the
   original programs (EXE, DLL, REN, LTO).
2. Learn file formats only from data files, public documentation and experiments.
3. Learn behaviour only from the manual and from playing the game.
4. Never commit original data. Users supply their own installation, which is
   opened read-only.
5. Bundled assets must be original work.

One exception to rule 1: the text table in the resource section of `CRES.DLL` is
read, with the published layout of Windows files. It holds only the words shown
on screen. No program code in that or any other file is read.
