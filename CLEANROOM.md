# Clean-room rules

1. Never read the original source code, and never disassemble or decompile the
   original programs (EXE, DLL, REN, LTO).
2. Learn file formats only from data files, public documentation and experiments.
3. Learn behaviour only from the manual and from playing the game.
4. Never commit original data. Users supply their own installation, which is
   opened read-only.
5. Bundled assets must be original work.

`CRES.DLL` is treated as a data file: the words shown on screen are kept in its text
table, which is found with the published layout of Windows files. Only that table is
read. No program code in that or any other file is read.

The code was generated with an AI (Claude), which both studied the data files and wrote
the engine. These rules describe how that was done. They are not a guarantee about what
the AI was trained on, and not legal advice.
