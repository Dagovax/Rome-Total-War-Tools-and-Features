# RTW Cas Tools

> **`RTW_CAS_v1.ms` is kept in this folder for reference only. It is no longer supported or maintained.**
> Use **`RTW_CAS_v2.ms`** (+ `RTWCas.dll`) for all new work. Everything below describes **v2**.

Import / export tool for Rome: Total War, Rome: Remastered (RR) and REX `.cas` models and animations, for
3ds Max. Developed and tested on 3ds Max 2018; it should also run on considerably older releases, since it
only needs MAXScript's `dotNetObject`/`dotNetClass` interop (supported since 3ds Max 9) and .NET Framework
4.0 for the compiled library (hosted by 3ds Max since the 2013 release) — but older versions than 2018
haven't actually been tested, so this isn't a guarantee. By Sirrianus Dagovax (Dagovax Games).

## What's new in v2

v2 is a full rewrite on top of a compiled library (`RTWCas.dll`) instead of v1's pure MAXScript `fseek`
parsing. It understands the complete CAS chunk layout across versions, instead of only the narrow
static-mesh case v1 handled. See [`RTW_CAS_v1.ms`'s header](RTW_CAS_v1.ms) for the old tool if you need to
compare behaviour, but do not use it for real work — it cannot export skeletons/skinned meshes at all, and
its animation import/export relies on fragile heuristics.

## Installation

Copy this folder's `RTW_CAS_v2.ms` and `RTWCas.dll` into your `3ds Max\scripts\RTWCas\` folder, then run the
script (or drag it onto the viewport). The tool appears in the **Utilities** panel under the name shown by
`RexCas_ToolName` (e.g. "RTW Cas Tools v2.1").

- If `RTWCas.dll` is missing, the library cannot load and the tool's functions will not work.
- Before running a downloaded copy, follow the unblocking steps below. The interface can appear even if
  Windows has blocked the library, leaving import/export unavailable.

### Windows: unblock the downloaded library

Only unblock files from a source you trust.

1. Close 3ds Max. In File Explorer, open your installed tool folder
   (for example, `C:\Program Files\Autodesk\3ds Max 2018\scripts\RTWCas\`). Right-click **RTWCas.dll**,
   choose **Properties > General**, check **Unblock** if present, then click **Apply** and **OK**.
2. Restart 3ds Max and run `RTW_CAS_v2.ms` again.

If **Unblock** is absent, that alone does not mean you need to change any configuration. First use a
local folder rather than a network share. If the error still specifically says **"An attempt was made to
load an assembly from a network location"** and mentions **loadFromRemoteSources**, the optional fallback
below may be needed.

### Optional fallback: .NET remote-source loading

**This changes the trust policy for assemblies loaded by 3ds Max, not just RTWCas. Prefer unblocking the
trusted download instead.** Do not change this setting on a managed PC without your administrator's approval.

1. Close 3ds Max. Open the folder containing **3dsmax.exe** in File Explorer. For a default 2015 install,
   this is `C:\Program Files\Autodesk\3ds Max 2015\`; substitute your actual version and install location.
2. Find **3dsmax.exe.config** next to that executable (not `3dsMax.ini`). Enable **File name extensions**
   in Explorer if needed, and make a backup of the config file before editing it. If it is missing, ask
   for support rather than creating a replacement.
3. Open **Notepad as administrator**, choose **File > Open**, select **All files**, and open that exact
   `3dsmax.exe.config` file. Inside its existing `<configuration>` element, add the following to the
   existing `<runtime>` element, or add `<runtime>` if none exists:

   ```xml
   <runtime>
     <loadFromRemoteSources enabled="true" />
   </runtime>
   ```

   Do not replace the rest of the file or duplicate existing `<runtime>` or `<loadFromRemoteSources>`
   elements; update the existing setting if present.
4. Save the original `.config` file (not `.config.txt`), restart 3ds Max, and run the script again.
   Restore your backup if Max no longer starts, and remove this setting if it does not resolve the issue.

## Scene conventions

- Nodes (bones) are helpers (Dummy / Point), Max bones, or biped parts linked under the root node. The root
  is named **"Scene Root"** for the RTW axis mapping, or **"Armature"** for the Collada mapping (as in v1).
  Export and animation import pick the mapping from the root's name; the game file itself always calls the
  node "Scene Root".
- The root is not a bone: it only holds the scene, with everything linked under it. Meshes are never skinned
  to it and it is never animated (animation import leaves it without keys).
- After every import (model, animation or sequence) the bones show their links to their child bones
  (**Display Links**), like the old CAS script; the root draws none. Display only.
- **"Ignore Hidden / Frozen"** applies to model and animation export (including bones/armatures and their
  descendants); disable it to include them anyway.
- Rigid meshes are linked to the node they follow. Each mesh with a Skin modifier is checked on export: when
  every vertex follows one bone it exports as **flexi** (one bone per vertex; vanilla RTW/RR), as soon as a vertex
  has two or more bones it exports as **weighted** (two bones blended, the two strongest per vertex, any pair; REX, and also OG RTW
  via `model_flexi_m`, though only in a limited form there).
- Collada / "Armature" scenes: every mesh is linked to the Armature and skinned; rigid meshes get a Skin
  modifier with one bone at full weight (meshes on the root itself are only linked, not skinned). A mesh
  skinned fully to one bone exports as a rigid mesh of that bone in engine / building scenes; unit (packed)
  scenes keep it a flexi mesh.
- User properties written on import / read on export:
  - **bones**: `cas_node_index`, `cas_base_pose` (game units), `cas_props`, `ForcePosition` / `SkipPosition`
    (v1's `InitialPosition` is used as a fallback when `cas_base_pose` is missing)
  - **root**: `cas_anim_format` (packed / scene) — the animation export format, set by the last import
  - **meshes**: `cas_mesh_index`, `cas_alpha`, `cas_props`, `cas_group`
- Imported normals come in as plain smoothing groups when those reproduce the file's normals, so the mesh can
  still be re-smoothed (Smooth modifier, smoothing groups). Only meshes with custom normals get explicit normals,
  which override smoothing groups (Edit Normals > Reset clears them). Exported normals are the final Max normals
  (explicit, or derived from smoothing groups).
- Vertex colours live in the vertex colour channel (map 0), vertex alpha in the alpha channel (map -2). The
  viewport shows them on meshes that use them (tinted for colour, white-with-alpha for alpha) — toggle via
  Object Properties > Display Properties > Vertex Channel Display.
- Alpha meshes (`cas_alpha`) get a copy of their material with the texture alpha as an opacity map so the
  viewport previews the transparency; this exports back as the same CAS material.

## Features

### Panel layout

- Below the Info header, the tool is split into collapsible sections: **Settings**, **Skeleton**, **Bone
  Flags**, **Import**, **Export**, **Animations** and **Debug**.
- All sections start collapsed. Click a section's title bar to expand or collapse it.
- Which sections are expanded is remembered while Max runs, also when the tool reopens after an import or a
  script reload. A new Max session starts with all sections collapsed again.
- The options in each section (checkboxes, spinners, dropdowns) are kept as well while Max runs.

### Model import

- **Import CAS** — imports a `.cas` model: rigid, flexi and weighted skinned meshes, and the skeleton.
  A model with no bones besides its Scene Root (e.g. most buildings and props) imports as plain meshes,
  without a root or armature; export writes the Scene Root by itself.
- **Materials** — only CAS materials that have a texture become a Max material, named after the texture name
  stored in the CAS without its folder (e.g. `##water.tga.dds`). Meshes whose CAS material has no texture get
  no material. The full texture name is kept with the material, so export writes it unchanged even when the
  texture file wasn't found.
- **Axis mapping (root)** — "Armature (Collada)" (default) or "Scene Root (RTW)", chosen before import.
- **Units / m** — Max units per game metre (CAS files store metres); import multiplies positions by this
  value, export divides by it, so use the same value both ways.
- **Import anim keys** — also imports the keyframes stored in the model file (unit models carry a stand
  animation). Sets the scene to 20 FPS, the rate the game plays animations at.

### Model export

- **Export CAS** — exports the scene as a `.cas` model.
- **Author** — when checked, exported models and animations get an `AUTHOR` line in their info block, above
  `CAS_TYPE`, `EXPORT_DATE` and `EXPORTER`, with the name picked in the list below it. **Edit...** opens a
  dialog to add, remove, rename and reorder the names. The names, the picked one and the checkbox are
  remembered between Max sessions (`plugcfg\RexCas.ini`).
- **Skinned meshes** — no setting: each skinned mesh is checked on export. Flexi when every vertex follows one
  bone (works in vanilla RTW and RR), weighted when a vertex has two or more bones: it blends the two strongest
  bones of each vertex (any pair, e.g. a bone and an ancestor) — supported by REX, and also by OG RTW via
  `model_flexi_m`, though only in a limited form there.
- **Selected meshes only** — export only the current selection.
- **Ignore Hidden / Frozen** — skip hidden/frozen meshes, bones and armatures (and their descendants).
- **Auto Smooth** — recomputes smoothing groups by face angle before export, with an **Angle** spinner for the
  threshold in degrees, like the old Smooth modifier's "Auto Smooth" button. Only applied to the temporary
  export copy, never the scene mesh itself; off by default, in which case normals are read as the mesh
  already has them (its own smoothing groups, or an Edit Normals modifier / explicit normals if present).
- **Animated (all frames)** — for animated buildings/engines: writes every frame of the animation range
  into the model file instead of just the bind pose.
- **Export LODs** — also writes reduced copies next to the full model: `name_lod0.cas` (full) and
  `name_lod1..3.cas`, with configurable **LOD1/2/3 pct** and a **Min. verts** floor. The reduction (quadric
  edge collapse: vertices are merged into neighbours, none added or moved) runs in the library while
  exporting, so the scene itself is never changed. UV seams, material/colour borders, open edges and hard
  edges keep their outline, and every vertex keeps its skin weights; normals are rebuilt where the
  reduction changed faces.
  The dropdown under it picks the file names: **lod0..lod3 (RR)** (`name_lod0.cas` .. `name_lod3.cas`) or
  **high..lowest (OG)**, as in the original RTW files (`name_high.cas`, `name_med.cas`, `name_low.cas`,
  `name_lowest.cas`). A LOD suffix on the picked file name is replaced; the choice is kept between Max sessions.
  **RR rules** follows the Remaster's LOD limits (kept between Max sessions):
  - skinned meshes are written weighted (`model_flexi_m`, up to 2 bones per vertex) in LOD0: RR crashes on a
    skinned LOD0 without one;
  - skinned meshes are written flexi (1 bone per vertex, the strongest) in LOD1..3;
  - a warning when a skinned model has more than 32751 vertices in a file, or a mesh of a static model has
    (counted as in the file, i.e. after splitting by uv seams and hard normals).

### Animation import

- **Import Animation** — imports a `.cas` animation. Scene CAS animations are matched to scene nodes by
  name; packed (game/unit) animations are applied directly to the scene skeleton in bone order.
- **Replace keys / Insert at start / Append at end** (`ddPlace`), with an **At frame** spinner for Replace.
- **Sync Pos** — when inserting/appending (or chaining a sequence), moves the skeleton horizontally so the
  joined animations don't jump.
- **Rotation controller** (Euler XYZ / TCB) — chosen when Replace creates new keys.
- **Import sequence** — pick several `.cas` animation files (multi-select), reorder them in a dialog (Up /
  Down buttons, or drag the rows by their handle; a folder-icon button lets you swap any file's path), then
  Import. Each animation starts the frame after the previous one ends; Replace/Insert/Append place the
  whole sequence, and Sync Pos joins the individual files to each other without a jump.
- **From .xml file** — instead of the sequence dialog, pick a sequence `.xml` (as written by "Export
  sequence") and import its animations in the order and with the paths recorded in the file directly. A
  file that has moved is also looked for next to the xml.
- Importing animation keys (single file, sequence, or model with "Import anim keys") sets the scene to
  20 FPS. Keys already in the scene keep their existing frame numbers.

### Animation export

- **Export Animation** — exports a `.cas` animation in the chosen format, one key per Max frame (the game
  plays packed/unit animations at 20 FPS).
- **Format** (`ddAnimFmt`): **Auto** (packed for skinned units / v1-style skeletons or after importing a
  packed animation, otherwise scene CAS), **Unit (packed)** (bone-order format used by `pack.dat`), or
  **Engine (scene CAS)** (named nodes, loaded as a loose file — siege engines, animated buildings).
- **Start Frame / End Frame**, with a **Sync** button to re-read the scene's animation range at any time.
  These follow the scene's animation range automatically (Time Configuration changes, imports), but values
  typed by hand are kept until the next sync.
- **Force no translations** — suppresses translation keys for every bone below the top level (the top-level
  bone still moves the whole skeleton); overrides any per-bone flags.
- **Export sequence** — export several animations at once: choose the output folder, then name each file
  and set its first/last frame (`+` adds a row, `-` removes one). **"Chain the frames automatically"** makes
  each file start the frame after the previous one ends, and `+`/`-` extend/split so the last file always
  ends on the scene's last frame. Packed animations need an odd frame count: even-length rows are flagged
  red (the file would lose its last frame on export) and `+` can split a row into two odd halves. Existing
  files on disk are listed before being overwritten; rows are restored for the same scene while its range
  is unchanged, and after "Import sequence" the rows start pre-filled from the imported files.
- **Write sequence .xml** — also writes a `.xml` next to the exported files (named in the sequence dialog)
  listing every file's full path and first/last frame, in order:
  ```xml
  <cas_sequence version="1">
    <animation file="F:\anims\walk.cas" start="0" end="40" />
    ...
  </cas_sequence>
  ```
  Paired with "Import sequence" > "From .xml file" to reload the same set of animations without rebuilding
  the sequence dialog. Also available from scripts via `RexCas_ImportAnimSequenceXml` /
  `RexCas_ExportAnimSequence` with an xml path.
- Animation import/export both require every bone to have a base pose (`cas_base_pose`, set by model
  import or by Grasp/Release); if any bone is missing one, the tool asks first and otherwise falls back to
  reading the pose from the (possibly already-animated) scene.

### Bone / pose tools

- **Grasp** — remembers the current model's base pose (skeleton positions) in memory; you can then switch
  scenes.
- **Release** — stores the grasped base pose onto the bones of the current scene (matched by name, else by
  order). Used by animation import and export.
- **Reset Bone / Reset All** — moves the selected bone(s), or every bone, back to its base-pose position at
  the current frame.
- **Force Transform / Skip Transform / Reset** (selection-only) — for animation export, forces translation
  keys to always be written for the selected bones, never written, or clears the override (keys are then
  only written when the bone actually moves).
- **Sync Bone** — keys a bone's world position and rotation to match a selected object on every frame of
  the animation range.
- **Deparent Bones** — links every bone straight to the root while keeping its world-space animation;
  useful for animated buildings, which have no real bone hierarchy.
- **Copy Frame / Paste Frame** — copies every bone's pose at the current frame into memory, and pastes it
  back (matched by name, else by order) into the same or another scene. **Current frame only** toggles
  whether pasting sets keyframes (animate on) or just repositions bones without keying.

### Misc

- **Dump CAS** — prints the full parsed contents of a `.cas` file to the MAXScript Listener (replaces v1's
  import/export log files).
- A dark-themed progress dialog (`RexCasProgress`) shows status during long import/export/LOD operations.

## Notes carried over from v1 that no longer apply

- v1's "Inverse Quaternion" and "Convert to TCB" export options are gone — v2 samples the final Max
  transforms directly, so controller type and quaternion handedness no longer matter.
- v1's per-operation log text files are replaced by "Dump CAS" and Listener output.

## Version history

See the revision history comment at the top of [`RTW_CAS_v2.ms`](RTW_CAS_v2.ms) for the full v1.0 → v2.1
changelog.
