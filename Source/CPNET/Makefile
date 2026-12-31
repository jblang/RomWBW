OBJECTS = cpn12mt.lbr cpn3mt.lbr cpn12duo.lbr cpn3duo.lbr cpn12ser.lbr cpn3ser.lbr cpn12z8c.lbr
DEST = ../../Binary/CPNET/
TOOLS = ../../Tools

include $(TOOLS)/Makefile.inc

cpn12%.lbr: CPNETVER=cpnet12
cpn3%.lbr: CPNETVER=cpnet3
%mt.lbr: HWVER=mt011
%duo.lbr: HWVER=duo
%ser.lbr: HWVER=serial

z80ctrl/snios.spr: z80ctrl/snios.asm
	cd z80ctrl && \
	CPMDIR80=$(TREEROOT)/Tools/cpm/ $(TREEROOT)/Tools/$(UNAME)/zxcc $(TREEROOT)/Tools/cpm/bin80/RMAC -snios && \
	CPMDIR80=$(TREEROOT)/Tools/cpm/ $(TREEROOT)/Tools/$(UNAME)/zxcc $(TREEROOT)/Tools/cpm/bin80/LINK -snios[OS]=snios

cpn12z8c.lbr: Makefile serial/cpnet12 $(wildcard serial/cpnet12/*) z80ctrl/snios.spr
	rm -f $@
	$(ZXCC) NULU --O -cpn12z8c -\<30 --X
	for f in `ls serial/cpnet12 | grep -v -E '^(snios\.spr|cpnboot\.com)$$'` ; \
	do \
	  $(ZXCC) NULU --O -cpn12z8c --A serial/cpnet12/$$f --X ; \
	done
	$(ZXCC) NULU --O -cpn12z8c --A z80ctrl/snios.spr --X

%.lbr:
	rm -f $@
	$(ZXCC) NULU --O -$(*F) -\<30 --X
	for f in `ls $(HWVER)/$(CPNETVER) | sort` ; \
	do \
	  $(ZXCC) NULU --O -$(*F) --A $(HWVER)/$(CPNETVER)/$$f --X ; \
	done

clean::
	rm -f z80ctrl/snios.rel z80ctrl/snios.sym z80ctrl/snios.prn z80ctrl/snios.spr *.lbr