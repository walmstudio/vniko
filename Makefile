.PHONY: all core-check linux psp psp-profile psp-deploy psp-pull psp-shell psp-psplink psp-check test-report-perf clean test-load test-linux scan-all music-test

V      ?= ./v_linux/v/vnew
VFLAGS := -g
CORE_CHECK ?= /tmp/oneshot-core-check
SDL_CFLAGS := $(shell pkg-config --cflags sdl2 2>/dev/null)
SDL_LIBS   := $(shell pkg-config --libs sdl2 openal 2>/dev/null)


# Original game data is never downloaded. The sibling game/ layout is also supported.
GAME_DIR ?= $(if $(wildcard $(CURDIR)/game/gamedata),$(CURDIR)/game,$(CURDIR)/../game)
PSP_OUTPUT ?= $(CURDIR)/exporters/psp-rust/dist
export V_C_ERROR_BUG_REPORT_DISABLED := 1

all: linux

core-check:
	@echo "[core] compile-check"
	$(V) $(VFLAGS) -o "$(CORE_CHECK)" cmd/loadtest/main.v

test-load: core-check
	@echo "[core] run gamedata load test"
	"$(CORE_CHECK)"

test-linux:
	$(V) -cc "$(CC)" test core exporters/linux_sdl2/openal
	CFLAGS="$(SDL_CFLAGS)" LDFLAGS="$(SDL_LIBS)" $(V) -cc "$(CC)" -d dynamic_boehm test exporters/linux_sdl2/src

linux:
	+bash tools/build-linux.sh "$(GAME_DIR)"

.PHONY: _linux-native
_linux-native: core-check
	@echo "[exporter] build linux/sdl2"
	@# The system Boehm GC avoids the bundled GC crash in Wayland/libdecor.
	$(V) $(VFLAGS) -d dynamic_boehm -cflags "$(SDL_CFLAGS)" -ldflags "$(SDL_LIBS) $(VNIKO_LOCAL_RPATH)" -o ./oneshot-linux exporters/linux_sdl2/src

psp:
	+bash exporters/psp-rust/build.sh --sprint --32mb --profile --cso --game "$(GAME_DIR)" --output "$(PSP_OUTPUT)"

psp-profile:
	$(MAKE) -C exporters/psp psp-profile

.PHONY: psp-benchmark
psp-benchmark:
	$(MAKE) -C exporters/psp psp-benchmark

psp-deploy:
	$(MAKE) -C exporters/psp psp-deploy PSP_MOUNT="$(PSP_MOUNT)" PROFILE="$(PROFILE)"

psp-psplink:
	$(MAKE) -C exporters/psp psp-psplink-deploy PSP_MOUNT="$(PSP_MOUNT)"

psp-pull:
	$(MAKE) -C exporters/psp psp-pull PSP_PULL_DEST="$(PSP_PULL_DEST)" PSP_PULL_PATTERN="$(PSP_PULL_PATTERN)"

psp-shell:
	$(MAKE) -C exporters/psp psp-shell

psp-check:
	$(MAKE) -C exporters/psp check-umd

test-report-perf:
	$(MAKE) -C exporters/psp test-report-perf

# scan-all: headless whole-gamedata per-sheet proof as a repo artifact
# (tools/scan_all_sheets.txt), with SDL disabled.
scan-all: linux
	@echo "[scan-all] headless proof -> tools/scan_all_sheets.txt"
	HEADLESS=1 timeout -k 2 120 ./oneshot-linux --scan-all > tools/scan_all_sheets.txt 2>&1
	@wc -l tools/scan_all_sheets.txt
	@grep -E 'scan-all-sheets: maps=|scan-all: maps=|collide-probe:|headless:' tools/scan_all_sheets.txt

# music-test: playback chooser (Ogg Vorbis -> libsndfile -> OpenAL).
music-test:
	$(V) $(VFLAGS) -cc "$(CC)" -o ./musictest cmd/musictest

clean:
	rm -f ./oneshot-linux ./cmd/loadtest/main /tmp/oneshot-core-check /tmp/oneshot-linux
	@echo "cleaned"
