@echo off
setlocal

set TOOLS=%~dp0..\..\Tools

set PATH=%TOOLS%\zxcc;%PATH%
set CPMDIR80=%TOOLS%\cpm\

zxcc nulu --O -cpn12mt "-<30" --A mt011/cpnet12/*.* --L --X || exit /b
zxcc nulu --O -cpn3mt "-<30" --A mt011/cpnet3/*.* --L --X || exit /b
zxcc nulu --O -cpn12duo "-<30" --A duo/cpnet12/*.* --L --X || exit /b
zxcc nulu --O -cpn3duo "-<30" --A duo/cpnet3/*.* --L --X || exit /b
zxcc nulu --O -cpn12ser "-<30" --A serial/cpnet12/*.* --L --X || exit /b
zxcc nulu --O -cpn3ser "-<30" --A serial/cpnet3/*.* --L --X || exit /b

pushd z80ctrl
zxcc rmac -snios || exit /b
zxcc link -snios[OS]=snios || exit /b
popd
python3 z80ctrl/mkndos3.py serial/cpnet3/ndos3.com z80ctrl/snios.spr z80ctrl/ndos3.com || exit /b
zxcc nulu --O -cpn12z8c "-<30" --A serial/cpnet12/*.* --A z80ctrl/snios.spr --D cpnboot.com --L --X || exit /b
zxcc nulu --O -cpn3z8c "-<30" --A serial/cpnet3/*.* --D ndos3.com --A z80ctrl/ndos3.com --L --X || exit /b

copy *.lbr ..\..\Binary\CPNET
