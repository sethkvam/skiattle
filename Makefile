# Skiattle's builds and checks by name. Each target runs the commands the README gives
# ("Running it", "Running the ski areas"); `make` alone lists them.
#
#   make build                   import, then build every scene from the data on disk
#   make rebuild                 the city's and the ski areas' pipelines, each with its scenes
#   make resorts AREAS=crystal   one ski area's pipeline and scene
#   make quick, make gate        tools/validate.sh quick, and the full gate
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
RIDER ?= ski
RUNS ?=

.DEFAULT_GOAL := help
.NOTPARALLEL:
.PHONY: help build import scenes city-scene resort-scenes rebuild city library resorts resort-runs osm fetch-crystal \
	quick gate gate-city physics runs verify previews play editor captures resort-captures bench \
	tasks env data

help: ## this list
	@awk 'BEGIN {FS = ":.*## "} /^##@/ {printf "\n%s\n", substr($$0, 5)} /^[a-z][a-z-]*:.*## / {printf "  %-16s %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@echo
	@echo "AREAS=crystal (or \"baker stevens\") limits the ski-area steps to those areas."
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
	cd pipeline && $(PY) -I 05_sources.py
	cd pipeline && $(PY) 10_lidar_tiles.py 8
	cd pipeline && $(PY) 20_merge_dem.py
	cd pipeline && $(PY) 30_buildings.py
	cd pipeline && $(PY) 25_water_levels.py
	cd pipeline && $(PY) 35_trees.py
	cd pipeline && $(PY) 36_tree_kinds.py
	cd pipeline && $(PY) 40_courses.py
	cd pipeline && $(PY) 45_space_needle.py
	cd pipeline && $(PY) 47_backdrop.py 3 2
	cd pipeline && $(PY) 50_export_engine.py 3 2
	cd pipeline && $(PY) 51_runs.py
	cd pipeline && $(PY) 50_export_engine.py 3 2
	cd pipeline && $(PY) 51_runs.py
	cd pipeline && $(PY) 55_snow_textures.py
	cd pipeline && $(PY) 56_street_spots.py
	cd pipeline && $(PY) features.py
	cd pipeline && $(PY) free_ride_streets.py
	cd pipeline && $(PY) walk_stairs.py
	$(IMPORT)
	$(CITY_SCENE)

library: ## the Central Library's shell, inside and doors alone, on a built city (2 min; no scene to rebuild)
	cd pipeline && $(PY) secret_library.py
	cd pipeline && $(PY) secret_library.py --verify
	$(IMPORT)

# r20_lidar.py keeps each 1 km tile already gridded under data/resorts/<key>/work/ and grids only what
# is missing, so a stopped run resumes. After an area's lidar source changes, move its work/dtm, dsm,
# first_n and first_multi_n aside first, or its old ground stays (README, Running the ski areas).
resorts: ## the ski areas' pipeline from their downloads, then their scenes (~53 min)
	cd pipeline && $(PY) -I r20_lidar.py $(AREAS)
	cd pipeline && $(PY) r30_trees.py $(AREAS)
	cd pipeline && $(PY) -I r48_lodges.py $(AREAS)
	cd pipeline && $(PY) r40_runs.py $(AREAS)
	cd pipeline && $(PY) r41_banked_slalom.py $(AREAS)
	cd pipeline && $(PY) r45_backdrop.py $(AREAS)
	cd pipeline && $(PY) r50_export.py $(AREAS)
	$(IMPORT)
	$(RESORT_SCENES)

# For data older than a PR that changed the runs (tools/check_scenes.py). It leaves out r20_lidar.py, r30_trees.py
# and r45_backdrop.py; after a PR that changed one of those, use make resorts.
resort-runs: ## the ski areas' lodges and runs on the ground on disk, then their scenes
	cd pipeline && $(PY) -I r48_lodges.py $(AREAS)
	cd pipeline && $(PY) r40_runs.py $(AREAS)
	cd pipeline && $(PY) r41_banked_slalom.py $(AREAS)
	cd pipeline && $(PY) r50_export.py $(AREAS)
	$(IMPORT)
	$(RESORT_SCENES)

osm: ## the ski areas' OSM again from Overpass (it can move the runs, so resorts skips it)
	cd pipeline && $(PY) r10_osm.py $(AREAS)

fetch-crystal: ## Crystal's flight lines from rockyweb: 2.9 GB, ~2.5 h, resumable
	cd pipeline && $(PY) -I r20_lidar.py --fetch crystal
	cd pipeline && $(PY) -I lazrange.py crystal

##@ Check

quick: ## tools/validate.sh quick: tracker, scenes, physics, ride mode (about a minute)
	tools/validate.sh quick

gate: ## tools/validate.sh: the full gate, on skis and on the board (about 25 min)
	tools/validate.sh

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
	cd pipeline && $(PY) r60_verify.py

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

bench: ## frame times on the bench's paths, per preset
	$(GODOT) --path game --script res://tools/bench.gd

##@ Set up

# An absolute prefix: on Windows micromamba writes a relative one into the files it patches (README, Windows).
env: ## the conda-forge environment in .tools/env (once, in the main checkout)
	micromamba create -y -p "$(CURDIR)/.tools/env" -f environment.yml

data: ## in a worktree: link .tools and clone the main checkout's data and generated files
	tools/link_main_data.sh
