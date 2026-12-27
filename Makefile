# ran-project 根 Makefile：subproject 声明分发到各程序目录；构建只在 build/ 中，install 安装到 .install/

include Makefile.common

subproject elf-ran: elf-ran
subproject std: std
subproject rasm: rasm
subproject rld: rld
subproject texted: texted
subproject rmake: rmake
subproject ranlang: ranlang
subproject metaverse: metaverse

.PHONY: all install test clean

all:
    $(RMAKE) elf-ran
    $(RMAKE) std
    $(RMAKE) rasm
    $(RMAKE) rld
    $(RMAKE) rmake
    $(RMAKE) ranlang
    $(RMAKE) texted

install:
    $(RMAKE) std install
    $(RMAKE) elf-ran install
    $(RMAKE) rasm install
    $(RMAKE) rld install
    $(RMAKE) rmake install
    $(RMAKE) ranlang install
    $(RMAKE) texted install

test: install
    $(RMAKE) rld test
    $(RMAKE) ranlang test

clean:
    $(RMAKE) std clean
    $(RMAKE) rasm clean
    $(RMAKE) rld clean
    $(RMAKE) elf-ran clean
    $(RMAKE) texted clean
    $(RMAKE) rmake clean
    $(RMAKE) ranlang clean
    $(RMAKE) metaverse clean
