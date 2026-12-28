JOBS ?= 2
.PHONY: build debug run check test benchmark smoke lint
build:
	FOLIO_JOBS=$(JOBS) Scripts/bundle.sh release

debug:
	FOLIO_JOBS=$(JOBS) Scripts/bundle.sh debug

run: build
	open dist/release/Folio.app

check:
	python3 -B Scripts/check.py --jobs $(JOBS) --tests '$(TESTS)'

test:
	FOLIO_LANGUAGE=ko swift test -j $(JOBS)

benchmark:
	FOLIO_BENCHMARK=10000 swift test -c release -j $(JOBS) --filter PerformanceTests

smoke: build
	python3 Scripts/smoke.py

lint:
	xcrun swift-format lint --strict --recursive Sources Tests Package.swift
	bash -n Scripts/bundle.sh Scripts/release.sh
	plutil -lint Resources/Info.plist
	python3 -B Scripts/strings.py
