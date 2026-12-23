# Red lines in Studio's Output that are not the game's

Found on 2026-12-21 by reading Studio's own log and the installed plugin files. **None of these comes from this
repository or from a place file**, so no commit can remove them. They are Studio plugins on the machine, and a plugin
runs in every Play session, on the server and the client.

| Line in Output | Where it really comes from | Fix |
|---|---|---|
| `cloud_319094400.Model.WeatherScript:35: attempt to call a nil value` | Plugin **319094400**: a weather model that somebody published as a plugin. Its script expects to stand in a Workspace. | Plugins tab, Manage Plugins, find 319094400, switch it off or remove it |
| `cloud_707865303.LocalScript` with `Sound is not a valid member of Workspace` | Plugin **707865303**: its whole code is `game.workspace.Sound:play()` | The same, for 707865303 |
| `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type` | The **Rojo plugin's** own notification sound | Harmless. In the Rojo panel, Settings, turn off *Play Sounds*. If the line stays, it is Rojo's to fix |

`cloud_<number>` is how Studio names a plugin installed from the marketplace; it is not a model in the place.

How to check: restart Studio, press Play, and look for red lines. What the repository does guarantee
(`tests/AssetIds.spec.luau`): none of these three ids, and no id a human did not report, is in the source.
