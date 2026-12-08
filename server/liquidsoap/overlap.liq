# Optional. Paste into AzuraCast: Broadcasting > Edit Liquidsoap Configuration,
# the custom section that sits BEFORE the crossfade block (custom_config_pre_fade).
#
# Requires the station's crossfade method = Disabled AND crossfade duration = 0,
# so default_fade is 0.00. Result: consecutive tracks overlap at full level for
# 0.5 s, with no fade. Remove this line to go back to no overlap at all.
settings.azuracast.default_cross := 0.50
