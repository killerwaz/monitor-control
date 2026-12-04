# Set up a monitor profile

A monitor profile records the colour mode that accepts RGB adjustments and the gain values for **Factory 6500K**. Both are optional. The app reads the profile at startup and when the control window opens. With multiple displays, the profile applies to the first physical monitor the app reads. Recheck the profile if you change the monitor or display order.

## Record the monitor’s values

1. Close the control window and start PowerShell in the repository folder. Save the current settings so you can return to them after measuring.

   ```powershell
   New-Item -ItemType Directory -Force .\calibration-backups | Out-Null
   .\tools\ddc.ps1 backup .\calibration-backups\display.json
   ```

2. For automatic colour-mode selection, choose the monitor’s user-adjustable RGB mode in its on-screen menu. Run `.\tools\ddc.ps1 get 0x14` and record the **Value** for **Colour preset**.
3. For the **Factory 6500K** button, select the monitor’s factory 6500 K mode in its on-screen menu and run `.\tools\ddc.ps1 get`. Record the **Value** for **Red gain**, **Green gain**, and **Blue gain** if all three are reported and fall in the app’s 0–100 range. Leave the entries empty if the monitor does not expose suitable values.
4. Restore the settings you backed up.

   ```powershell
   .\tools\ddc.ps1 restore .\calibration-backups\display.json
   ```

## Save the profile

Create `monitor-profile.ini` beside the **running** `brightness.ahk`. For the default install, the folder is `%ProgramFiles%\BrightnessHotkeys`. Start with these blank entries and fill in only the values from your monitor.

```ini
[Colour]
UserPreset=
FactoryRed=
FactoryGreen=
FactoryBlue=
```

| Entry | Accepted value | Effect |
| --- | --- | --- |
| `UserPreset` | A decimal integer from 0 to 255 | Switches the first monitor to this mode when the window opens. Leave blank to select a mode on the monitor yourself. |
| `FactoryRed`, `FactoryGreen`, `FactoryBlue` | Three decimal integers, each from 0 to 100 | **Factory 6500K** writes the three gains when the current mode accepts RGB adjustments. All three values are required. |

Close and reopen the control window to load your edits. The repository’s ignore rules cover `monitor-profile.ini` and the `calibration-backups` directory. The installer’s original backup is separate and is used by the **Original** button.
