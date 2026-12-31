# Skiattle's builds and checks by name. Each target runs the commands the README gives
# ("Running it", "Running the ski areas"); `make` alone lists them.
#
#   make build                   import, then build every scene from the data on disk
#   make rebuild                 the city's and the ski areas' pipelines, each with its scenes
#   make resorts AREAS=crystal   one ski area's pipeline and scene
#   make city FROM=51            a pipeline from one step on (tools/pipeline.sh names them)
#   make check                   pick the checks from the diff and run them (BASE= overrides origin/main)
#   make quick                   tools/validate.sh quick: with the PR's own tests, most PRs' gate (AGENTS.md)
#   make rides                   quick and the full ride runs, for a change that can move a ride
#   make gate                    the full gate, which runs once a night on main
#
# Headless Godot runs through tools/godot.sh, which gives each run a timeout and fails on a
# script error. The pipeline needs .tools/env (make env, once, in the main checkout); in a
# worktree, make data links it and clones the data first.

PY := ../.tools/env/bin/python
GODOT ?= $(firstword $(shell command -v godot 2>/dev/null) /Applications/Godot_mono.app/Contents/MacOS/Godot)
export GODOT
HEADLESS := $(dir $(lastword $(MAKEFILE_LIST)))tools/godot.sh
IMPORT := $(HEADLESS) -t 300 -n 3 --import
CITY_SCENE := $(HEADLESS) -t 900 -n 3 --script res://tools/build_scene.gd
RESORT_SCENES = $(HEADLESS) -t 300 -n 3 --script res://tools/build_resort_scene.gd -- $(AREAS)

AREAS ?=
AREA ?=
FROM ?=
RIDER ?= ski
RUNS ?=

.DEFAULT_GOAL := help
.NOTPARALLEL:
.PHONY: help build import scenes city-scene resort-scenes rebuild city library suzzallo underground needle resorts resort-runs osm fetch-crystal \
	check quick rides gate gate-city physics runs verify previews play editor captures resort-captures winter-captures bench \
	look tasks env data

help: ## this list
	@awk 'BEGIN {FS = ":.*## "} /^##@/ {printf "\n%s\n", substr($$0, 5)} /^[a-z][a-z-]*:.*## / {printf "  %-16s %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@echo
	@echo "AREAS=crystal (or \"baker stevens\") limits the ski-area steps to those areas."
	@echo "FROM=51 or FROM=r48 starts make city or make resorts at that step, and runs every step after it."
	@echo "make runs AREA=crystal RIDER=snowboard RUNS='\"pickhandle ridge\"' rides one run alone, with a trace."

##@ Build from the data on disk

build: ## import, then build every scene
	$(IMPORT)
	$(CITY_SCENE)
	$(RESORT_SCENES)

import: ## Godot's import of game/, after a pipeline step writes assets
	$(IMPORT)

scenes: city-scene resort-scenes ## game/seattle.tscn and the ski areas' scenes

city-scene: ## game/seattle.tscn, with the street spots and the built features
	$(CITY_SCENE)

resort-scenes: ## game/resorts/<key>/<key>.tscn for AREAS (all three by default)
	$(RESORT_SCENES)

##@ Rebuild from the sources (the pipeline)

rebuild: city resorts ## both pipelines, each followed by import and its scenes

city: ## the city's pipeline, then its scene (~35 min on a Mac with its sources there; 87 min on Windows from nothing)
	tools/pipeline.sh city $(if $(FROM),--from $(FROM))

library: ## the Central Library's shell, inside and doors alone, on a built city (2 min; no scene to rebuild)
	cd pipeline && $(PY) secret_library.py
	cd pipeline && $(PY) secret_library.py --verify
	$(IMPORT)

suzzallo: ## Suzzallo's shell, doors and Reading Room alone, on a built city (1 min; leaves the manifest, so no scene to rebuild)
	cd pipeline && $(PY) secret_suzzallo.py
	cd pipeline && $(PY) secret_suzzallo.py --verify
	$(IMPORT)

underground: ## the Seattle Underground under First Avenue, on a built city (under a minute; no scene to rebuild)
	cd pipeline && $(PY) secret_underground.py
	cd pipeline && $(PY) secret_underground.py --verify
	$(IMPORT)

needle: ## the Space Needle's shell, cut, and its elevators and deck, on a built city (under a minute; no scene to rebuild)
	cd pipeline && $(PY) secret_needle.py
	cd pipeline && $(PY) secret_needle.py --verify
	$(IMPORT)

# r20_lidar.py keeps each 1 km tile already gridded under data/resorts/<key>/work/ and grids only what
# is missing, so a stopped run resumes. After an area's lidar source changes, move its work/dtm, dsm,
# first_n and first_multi_n aside first, or its old ground stays (README, Running the ski areas).
resorts: ## the ski areas' pipeline from their downloads, then their scenes (~53 min)
	tools/pipeline.sh resorts $(if $(FROM),--from $(FROM)) $(AREAS)

# For data older than a PR that changed the runs (tools/check_scenes.py). It leaves out r20_lidar.py, r30_trees.py
# and r45_backdrop.py; after a PR that changed one of those, use make resorts.
resort-runs: ## the ski areas' lodges and runs on the ground on disk, then their scenes
	cd pipeline && $(PY) -I r48_lodges.py $(AREAS)
	cd pipeline && $(PY) r40_runs.py $(AREAS)
	cd pipeline && $(PY) r41_banked_slalom.py $(AREAS)
	cd pipeline && $(PY) r50_export.py $(AREAS)
	$(IMPORT)
	$(RESORT_SCENES)

# Their pictures are in git, so a checkout has them: this is for a change to one of the steps. The first run fetches the sources
# into data/look (some 600 MB, Poly Haven, CC0), and the last step photographs the crowns in Godot, on a display.
look: ## the photographed skies, scanned surfaces, boughs and far trees (task V19; ~3 min once fetched)
	cd pipeline && $(PY) 58_skies.py
	cd pipeline && $(PY) -I 59_surfaces.py
	cd pipeline && $(PY) -I 60_sprays.py
	$(IMPORT)
	cd pipeline && $(PY) 61_far_trees.py
	$(IMPORT)

osm: ## the ski areas' OSM again from Overpass (it can move the runs, so resorts skips it)
	cd pipeline && $(PY) r10_osm.py $(AREAS)

fetch-crystal: ## Crystal's flight lines from rockyweb: 2.9 GB, ~2.5 h, resumable
	cd pipeline && $(PY) -I r20_lidar.py --fetch crystal
	cd pipeline && $(PY) -I lazrange.py crystal

##@ Check

check: ## select and run checks for this diff (BASE= overrides origin/main)
	python3 -I tools/change_gate.py --run $(if $(BASE),--base "$(BASE)")

quick: ## tools/validate.sh quick: tracker, tools, scenes, physics, the figure, ride mode (about a minute)
	sh tools/validate.sh quick

rides: ## quick, then the city's and the ski areas' rides on skis and the board, side by side (about 6 min more)
	sh tools/validate.sh quick
	sh tools/validate.sh --only physics,city_runs_ski,city_runs_snowboard,start_check,ride_order,runs_baker_ski,runs_stevens_ski,runs_crystal_ski,runs_baker_snowboard,runs_stevens_snowboard,runs_crystal_snowboard

gate: ## tools/gate.sh: the full gate, its steps side by side, run once a night on main
	tools/gate.sh

gate-city: ## tools/validate.sh city: quick, plus the city's runs, features and events
	tools/validate.sh city

physics: ## the rider physics check, on skis and on the snowboard
	$(HEADLESS) -t 300 --fixed-fps 60 --script res://tools/test_rider_physics.gd

runs: ## ride the city's runs, or AREA's, on RIDER (RUNS names some to ride alone)
	$(HEADLESS) -t 1800 --fixed-fps 60 --script res://tools/test_runs.gd -- \
		$(if $(AREA),--scene res://resorts/$(AREA)/$(AREA).tscn) --rider $(RIDER) $(RUNS)

verify: ## the pipeline's checks against its sources, and the engine's (reports under data/)
	cd pipeline && $(PY) 65_checkpoints.py
	$(HEADLESS) -t 600 --script res://tools/verify_engine.gd
	cd pipeline && for s in 60_verify_alignment 62_verify_towers 64_verify_models 75_photo_match \
		82_verify_composition 85_capture_points 80_verify_report 70_overview_map; do $(PY) $$s.py || exit 1; done
	cd pipeline && $(PY) secret_library.py --verify
	cd pipeline && $(PY) secret_suzzallo.py --verify
	cd pipeline && $(PY) secret_underground.py --verify
	cd pipeline && $(PY) secret_needle.py --verify
	cd pipeline && $(PY) r60_verify.py
	cd pipeline && $(PY) -I r62_verify_lodges.py baker

previews: ## CPU renders of the capture views -> data/out/preview/, data/resorts/<key>/preview/
	cd pipeline && $(PY) 90_preview.py
	cd pipeline && $(PY) r65_preview.py $(AREAS)

tasks: ## the open tasks, then those ready to take
	tools/tracker.sh open
	@echo
	tools/tracker.sh ready

##@ Look (these need a display)

play: ## the game, in a window
	$(GODOT) --path game

editor: ## the Godot editor on game/
	$(GODOT) -e --path game

captures: ## the city's capture views -> game/captures/
	$(GODOT) --path game --script res://tools/capture.gd

resort-captures: ## the ski areas' capture views, for AREAS
	$(GODOT) --path game --script res://tools/capture_resorts.gd $(if $(AREAS),-- $(AREAS))

winter-captures: ## the ski areas' winter pass on High and Medium, for AREAS -> game/captures/resort_winter/
	$(GODOT) --fixed-fps 60 --path game --script res://tools/capture_resorts.gd -- --winter $(AREAS)

bench: ## frame times on the bench's paths, per preset
	$(GODOT) --path game --script res://tools/bench.gd

##@ Set up

# An absolute prefix: on Windows micromamba writes a relative one into the files it patches (README, Windows).
env: ## the conda-forge environment in .tools/env (once, in the main checkout)
	micromamba create -y -p "$(CURDIR)/.tools/env" -f environment.yml

data: ## in a worktree: link .tools and clone the main checkout's data and generated files
	tools/link_main_data.sh
