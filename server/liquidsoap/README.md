# Liquidsoap: crossfade and overlap

AzuraCast generates Liquidsoap's config from its settings. You do not edit
`liquidsoap.liq` directly; you add custom code in **Broadcasting > Edit
Liquidsoap Configuration**, which has several insertion points. The only one
used here is the section that is written **before the crossfade block**
(`custom_config_pre_fade` in the API), so an assignment there overrides the
value AzuraCast writes from the station settings.

## Option A: crossfade off (recommended starting point)

In the station's settings (Edit Station Settings, AutoDJ section) set **both**:

- Crossfade Method: Disabled (`crossfade_type: "none"`)
- Crossfade Duration (Seconds): 0 (`crossfade: 0`)

Choosing "Disabled" alone does **not** stop tracks overlapping. It skips the
`cross.smart` and `cross.simple` paths, but the fallback still mixes the old
and new tracks with fades of `default_fade`, and `default_fade` is taken from
the duration number regardless of the method. Only with the duration at 0 do
you get `default_fade := 0.00`, `default_cross := 0.00`,
`enable_crossfade := false`. Judge by `enable_crossfade` in the generated
config; the `crossfade_type` line reads "normal" either way.

No custom Liquidsoap code is needed for Option A.

## Option B: a short, hard overlap

If you want station IDs to "step on" the end of one song and the start of the
next, as on a tight live board, use crossfade method Disabled and duration 0
as above, and add one line to the pre-fade custom section:

```liquidsoap
settings.azuracast.default_cross := 0.50
```

See [`overlap.liq`](overlap.liq). With fades at 0 the fallback path mixes the
two tracks at full level for 0.5 s: an overlap, not a fade. The UI cannot
express this because its single number sets fade = N and window = N x 1.5.

Caveat, measured: most commercial files end in up to a second or more of
near-silence, so a 0.5 s window usually overlaps silence and is inaudible
until each track has real cue points. Station IDs, which are hot from the
first sample, are where it is audible.

## Applying any change safely

1. Saving in the UI or `PUT /api/station/{id}/liquidsoap-config` **verifies**
   the config and returns an error if Liquidsoap rejects it. It **stores the
   section before verifying**, so after an error, clear the section or the next
   restart will write the broken config.
2. Saving does not reload the running Liquidsoap. Restart the backend:
   `POST /api/station/{id}/backend/restart`. Listeners stay connected through a
   short gap; a full station restart would also bounce Icecast.
3. Prove it from the log, not the UI. In the station's `config/liquidsoap.log`:
   - `default_fade` / `default_cross` in the generated `liquidsoap.liq`
   - for Option B, every transition logs `Analysis: ... (0.50s / 0.50s)`.
