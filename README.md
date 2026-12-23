# Select to Sheet for Aseprite

English | [日本語](README_ja.md)

An Aseprite script that crops the canvas selection and saves it as a sprite sheet PNG.

It can split the sheet by layer, by frame, or both.

<table><tr>
    <td><img src="./img/screenshot.png" alt=""></td>
    <td><img src="./img/sheet.png" alt=""></td>
</tr></table>


## Features

- Arranges the selected layers by frame, by layer, or in a grid of both, and saves them as a single PNG
- Crops only the area selected on the canvas (the whole canvas if nothing is selected), or the area of a slice
- Applies layer and cel opacity and blend modes, so the result looks the same as in Aseprite
- Never modifies the original sprite, and does not use the clipboard

## Requirements

- Tested with Aseprite v1.3.18.6

## Installation

1. Download `select-to-sheet.lua` from this repository
2. In Aseprite, choose `File > Scripts > Open Scripts Folder` to open the scripts folder
3. Put `select-to-sheet.lua` in that folder
4. In Aseprite, choose `File > Scripts > Rescan Scripts Folder`
5. You're done when `select-to-sheet` appears under `File > Scripts`

If you use it often, assign a shortcut key in `Edit > Keyboard Shortcuts`.

## Usage

1. Select an area on the canvas. To use the whole canvas, or to use a slice (`Mode`: `Slice`), you don't need a selection.
2. In the timeline, select the layers you want in the sheet (to select more than one, hold Shift and click each one)
3. Choose `File > Scripts > select-to-sheet`
4. Set the options in the dialog and click OK

### Dialog

| Option | Description |
|---|---|
| `Mode` | How to decide the area of each cell: `Select` (the canvas selection) or `Slice` (a slice). Available only when the sprite has slices |
| `Slice` | The slice to use. Available only when `Mode` is `Slice` |
| `Sheet` | How to build the sheet: `frame`, `layer`, or `frame & layer` |
| `Horizontal` | What to lay out horizontally: `Layers` or `Frames`. Available only when `Sheet` is `frame & layer` |
| `Hidden` | How to handle hidden layers: `Skip`, `Blank`, or `Show` (see [Hidden layers](#hidden-layers)) |
| `Output` | The file to save to. Defaults to `<sprite name>_sheet.png` in the same folder as the sprite |

All options except `Output` remember the values you chose last time (the first time: `Select`, the first slice, `frame & layer`, `Layers`, and `Skip`). If the slice you chose last time is not in the sprite, the first slice is selected.

Slices are listed in name order (case-insensitive, with numbers compared by value, so `slice2` comes before `slice10`). If several slices have the same name, the second and later ones are shown as `name (2)` and so on.

### Layout by `Sheet`

| `Sheet` | Layout |
|---|---|
| `frame & layer` | A grid of the selected frames × the selected layers |
| `layer` | Uses only the current frame and places the selected layers in a single row |
| `frame` | Merges the selected layers into one image and places the selected frames in a single row |

With `frame & layer`, the layout depends on `Horizontal`.

| `Horizontal` | Columns (horizontal) | Rows (vertical) |
|---|---|---|
| `Layers` | Layers (bottom layer on the left) | Frames (lowest frame number at the top) |
| `Frames` | Frames (lowest frame number on the left) | Layers (bottom layer at the top) |

With `layer` and `frame`, the cells start from the bottom layer or the lowest frame number on the left.

`frame & layer` and `frame` use only the frames selected in the timeline. If no frames are selected, only the current frame is used.

### Hidden layers

`Hidden` controls what happens when a selected layer is hidden.

| `Hidden` | Selected layer is hidden | Parent group of the selected layer is hidden |
|---|---|---|
| `Skip` | Skipped | Skipped |
| `Blank` | Exported as a transparent cell | Exported as a transparent cell |
| `Show` | Shown and exported | Exported as a transparent cell |

- With `Blank` and `Show`, the number of cells always matches the number of selected layers
- With `Show`, a selected hidden group is shown and merged. Hidden layers inside the group are not merged
- When `Sheet` is `frame`, the selected layers are merged into one image, so `Skip` and `Blank` give the same result

## Details

- With `Mode` set to `Select`, each cell is the size of the rectangle that encloses the selection. If the selection is not a rectangle (for example, made with the lasso), pixels outside the selection become transparent
- With `Mode` set to `Slice`, each cell is the size of the slice. The canvas selection is ignored
- **When you select a group, its contents are merged into a single cell**
- **When you select both a group and a layer inside it, only the group is used**
- **`Hidden` controls how hidden layers are handled. Hidden layers inside a group are never merged, whatever the setting**
- If the output file already exists, the script asks before overwriting it
- The output is always an RGBA PNG. Indexed sprites are converted using the colors of the first palette

## Notes

- The first time you run the script, Aseprite may ask whether to allow file access. This is for the settings file that stores your last choices (`select-to-sheet.ini` in Aseprite's user configuration folder) and for writing the PNG. Choose "Give full trust to this script" to stop being asked
- Flipped tiles in tilemap layers are not supported
- Slice keys that change the slice per frame are not supported; the same slice bounds are used for every frame. 9-slice centers and pivots are ignored
- Cel z-index is ignored; cels are drawn in layer order

## License

[MIT License](LICENSE)
