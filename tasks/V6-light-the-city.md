# V6: Carry blue hour and weather across Seattle

State: open
Status: blocked
Lane: Look
Needs: V10, V5
Branch: -

## Task

Share the sky, sun, fog, window emission and snow response from game/v3/winter.gd
with normal Seattle rendering. Keep the existing time and preset controls authoritative.
Use blue hour as the reference and retain distinct morning and overcast looks. Restore
prior environment state on exit. Preserve Medium and existing defaults. V15 owns optional trials.

## Touches

game/assets/environment.tres, sky and lighting shaders, game/scripts/settings.gd, settings_screen.gd and game/tools/test_settings.gd.

## Done when

- [ ] Pass settings including repeated changes of preset, light and scene. Verify no duplicate sun, weather emitter or material mutation across maps.
- [ ] Pair both descents and Kerry Park in all three lights. Check snow contrast, warm windows, skyline separation, rider visibility and HUD readability.
- [ ] Record shared performance and trace checks. Obtain owner display review.

## Comments

### 2026-11-03

Filed from the owner's notes. It waits on V3, so it runs only after the owner has chosen to stay in Godot.

### 2026-12-12

Rescoped after the two V3 rides. Follow the [shared rollout checks](../docs/V3-ROLLOUT.md).
