/*
    RTWCas Importer / Exporter v2 for 3ds Max
    Developed and tested on 3ds Max 2018; likely also works on older releases back to 3ds Max 2013, since it
    only needs MAXScript's dotNetObject/dotNetClass interop and .NET Framework 4.0 for the compiled library,
    but earlier versions have not been tested.
    by Sirrianus Dagovax (dagovax@gmail.com)

    Please do not distribute any part of this script without permission.
    Also, please email me or visit my thread if you have found any bugs.

    Revision history:
    v1.0  -- initial version with animation
    v1.1  -- Grasp / Release; animation frames
    v1.2  -- fixed errors due to duplicate functions
    v1.3  -- fixed rotation quat issue and doubled distance values during export
    v1.4  -- animation import with Euler XYZ or TCB rotation controllers
    v1.5  -- copy / paste animation frames
    v1.6  -- fixed distance values and root bone positioning in animation export
    v1.7  -- ForcePosition / SkipPosition bone flags
    v1.8  -- model import / export (static meshes)
    v1.9  -- model import / export axis matches IWTE
    v1.20 -- boolean writing fix for older Max versions
    v2.00 -- rewrite on a C# library: skinned (flexi / weighted) meshes, all CAS model types, scene and packed
             animations, automatic animation format, progress dialog
    v2.01 -- Auto Smooth export option: optional angle-based smoothing groups on the export snapshot only
    v2.02 -- model import: root-only files import as plain meshes, Collada axis by default, untextured materials
             are not created and textured ones are named after their texture; normals stay smoothing groups (re-smoothable)
             when those reproduce the file's normals, explicit only otherwise
    v2.03 -- "Author" export option (AUTHOR line in the info block, kept in RexCas.ini); info block values aligned
    v2.04 -- Author picked from a list of names (Edit... dialog to add, remove, rename and reorder them); reloading
             the script no longer leaves a second copy of the tool in the Utilities panel
    v2.05 -- the panel sections (Settings, Skeleton, Bone Flags, Import, Export, Animations, Debug) are collapsible
             rollouts: collapsed when Max starts, then they keep the state you give them while Max runs
    v2.06 -- after every import the links between the bones are shown (Display Links), as in the old CAS script
    v2.07 -- the root ("Scene Root" / "Armature") is never skinned to or animated: Collada rigid meshes on the root
             are linked to it without a Skin modifier, animation import leaves the root unkeyed
    v2.08 -- LOD file names: name_lod0..3 (RR) or name_high / _med / _low / _lowest (original RTW), picked under
             "Export LODs" and kept between Max sessions
    v2.10 -- skinned meshes are exported flexi or weighted per mesh, from their weights (the "Skinned meshes as"
             option and the cas_kind mesh property are gone); "RR rules" LOD option (weighted LOD0, flexi LOD1..3,
             32751 vertex warnings); fixed model export failing in a freshly started Max; skin weights read
             exactly from the file on import (older Max releases could leave extra bone weights)

    Import / export of Rome: Total War CAS models (rigid, flexi and weighted skinned meshes) and animations
    (scene CAS and the packed format the game uses for units).

    All file handling and maths lives in the C# library in .\src, which is compiled in memory when this
    script loads (no build step). This script only creates and reads the Max scene.

    Scene conventions
      - Nodes (bones) are helpers (Dummy / Point), Max bones or biped parts linked under the root node.
        After every import (model, animation, sequence) every bone shows its links to its child bones (Display
        Links), so the skeleton is visible; the root draws none. Display only.
        The root is not a bone: it only holds the scene (everything is linked under it). Meshes are never skinned
        to it and it is never animated: animation import leaves it without keys.
        The root is "Scene Root" for the RTW axis mapping and "Armature" for Collada (as in v1); export and
        animation import pick the mapping from the root name. The game file always calls it "Scene Root".
        The Axis mapping defaults to Collada ("Armature"); it is used for model import and scenes without a root.
      - A model with no nodes besides its root imports as plain meshes without a root; export writes the file's
        "Scene Root" by itself.
      - Materials: only CAS materials with a texture are created, named after the texture name in the CAS without
        its folder (e.g. ##water.tga.dds); meshes with an untextured material get none. The full texture name
        (with its folder) is kept in the material's app data, so export writes it unchanged even when the texture
        file was not found.
      - The tool lives in the Utilities panel under the name stored in RexCas_ToolName. Its sections are rollouts
        added under it (RexCas_Rollouts), collapsed at first; click a section's title bar to expand it.
      - Exported files carry an info block (AUTHOR, CAS_TYPE, EXPORT_DATE, EXPORTER); AUTHOR is written when
        "Author" is checked, with the name picked in the list under it (Edit... manages the names). The names, the
        picked one and the checkbox are kept in plugcfg\RexCas.ini (sections Authors and Export).
      - "Ignore Hidden / Frozen" applies to model and animation export, including bones, armatures and their
        descendants. Disable it to include them. CAS still requires its own "Scene Root" file node.
      - Rigid meshes are linked to the node they follow. Each mesh with a Skin modifier is checked on export: flexi
        (one bone per vertex, vanilla RTW) when every vertex follows one bone, else weighted (two bones blended,
        any two: the 2 strongest per vertex).
      - Collada ("Armature"): every mesh is linked to the Armature and skinned; rigid meshes get a Skin modifier
        with their one bone at full weight. A mesh skinned fully to one bone exports as a rigid mesh of that bone
        in engine / building scenes; unit (packed) scenes keep it a flexi mesh.
      - User properties written on import and read on export:
          bones:  cas_node_index, cas_base_pose (game units), cas_props, ForcePosition / SkipPosition
                  (the v1 script's InitialPosition is used when cas_base_pose is missing)
          root:   cas_anim_format (packed / scene): the animation export format, set by the last import
          meshes: cas_mesh_index, cas_alpha, cas_props, cas_group
      - Imported normals come in as smoothing groups when those give the CAS normals (the mesh stays re-smoothable
        with a Smooth modifier), else as explicit normals, which override smoothing groups (Edit Normals > Reset
        clears them). Exported normals are the final Max normals (explicit or from smoothing groups).
      - "Auto Smooth" recomputes smoothing groups by face angle before export (like the old Smooth modifier's
        Auto Smooth button), only on the temporary export snapshot; the scene mesh and its own smoothing
        groups are never touched. Off by default: normals are read as the mesh already has them.
      - Vertex colours live in the vertex colour channel (map 0), vertex alpha in the alpha channel (map -2).
        On import the viewport shows them on meshes that use them (tinted: colour, white with alpha: alpha);
        switch in Object Properties > Display Properties > Vertex Channel Display.
      - Alpha meshes (cas_alpha) get a copy of their material with the texture alpha as opacity map, so the
        viewport shows their transparency; it exports as the same CAS material.
      - "Export LODs" writes name_lod0.cas and reduced copies name_lod1..3.cas (percent of the vertices per LOD) in
        one go; the names can also be name_high / _med / _low / _lowest.cas, as in the original RTW files. The reduction runs in the library while exporting (quadric edge collapse: vertices are merged into
        a neighbour, none are added or moved), so the scene is not changed; uv seams, material / colour borders
        and open edges keep their outline, hard edges are kept by their sharpness and every vertex keeps its skin.
        Normals are rebuilt from the smoothing where the reduction changed the faces.

    Animations
      - Animation export format: "Auto" picks packed (unit animations in data\animations) when the scene came from a
        packed animation or a skinned unit model, scene CAS (engines, buildings: the game loads loose .cas
        files as scene CAS) otherwise. Scenes without the root property: packed when a mesh has a Skin
        modifier or the skeleton has v1 InitialPosition properties.
      - Import can replace the keys, insert the animation before them or append it after them; "Sync root
        position" moves the joined animation horizontally so the skeleton does not jump.
      - Importing animation keys (animations, sequences, models with "Import anim keys") sets the scene to 20 FPS,
        the rate the game plays animations at (one game frame per Max frame). Keys already in the scene keep their
        frame numbers.
      - Animation import and export need the base pose of every bone (cas_base_pose, set by model import or by
        Grasp / Release). Import / Export Animation asks first when bones have none: the pose is then read from the
        scene, which is wrong once it is animated (an animation imported after another one comes in offset).
      - "Import sequence" imports several animations back to back: pick the files (multi-select), put them in order
        in the list (arrows or drag by the handle; the folder button swaps a file), then Import. Each animation
        starts on the frame after the previous one ends; Replace / Insert / Append place the whole sequence, and
        Sync Pos (also available with Replace) joins the files to each other without a jump.
      - Export Start / End Frame follow the animation range of the scene: they are synced when the range changes
        (Time Configuration, imports) and when a scene is opened, reset or created. Values typed in stay until then;
        "Sync" re-reads the range at any time.
      - "Export sequence" exports several animations at once: pick the output folder, then give every file a name and
        its first / last frame (both included); + adds a file, - removes one. "Chain the frames automatically" starts
        each file on the frame after the previous one ends, and + / - make the last file end on the last frame of the
        scene (+ splits the last file when it already ends there). Off: every frame is set by hand. Existing files are
        listed before they are replaced; the rows come back for the same scene while its range is unchanged. After
        "Import sequence" the rows start as the imported files (their names and frames). Packed animations need an
        odd number of frames: even lengths are marked red (the file loses its last frame) and + splits into odd halves.
      - Sequence .xml: "Write sequence .xml" (under Export sequence) also writes a .xml next to the files, named in
        the sequence dialog, listing every file's full path and first / last frame in order:
          <cas_sequence version="1"> <animation file="F:\anims\walk.cas" start="0" end="40" /> ... </cas_sequence>
        "From .xml file" (under Import sequence) picks such a .xml and imports its files in that order, back to back,
        without the sequence dialog (a file that moved is also looked for next to the xml). RexCas_ImportAnimSequenceXml
        / RexCas_ExportAnimSequence xml: do the same from scripts.
      - v1's "Inverse Quaternion" and "Convert to TCB" export options are gone: v2 samples the final Max
        transforms, so the controller type and quaternion handedness no longer matter. Log files are replaced
        by "Dump CAS..." and the Listener output.
      - To hand out the tool without its C# sources, run build_dll.ps1 (compiles and signs src\*.cs into RTWCas.dll) and give
        out RTW_CAS_v2.ms + RTWCas.dll without the src\ folder; RexCas_Load uses src\ when present (so this copy
        keeps compiling live), else the prebuilt RTWCas.dll. A .dll can still be decompiled back to readable C#
        with free tools (ILSpy, dnSpy); this only keeps the source out of the folder, it is not obfuscation.
*/

global RexCas_Version = 2.10
global RexCas_Asm
global RexCas_AsmStamp
global RexCas_Dir = getFilenamePath (getThisScriptFilename())
global RexCas_Axis
global RexCas_Scale
global RexCas_NoUI
global RexCasTools
-- the collapsible sections of the tool (rollouts added under RexCasTools) and which of them are expanded
global RexCasRoSettings, RexCasRoSkeleton, RexCasRoFlags, RexCasRoImport, RexCasRoExport, RexCasRoAnims, RexCasRoDebug
global RexCas_Sections
global RexCasProgress
global RexCas_ProgPct = -1
global RexCas_ProgText = ""
global RexCas_ProgPump = 0
global RexCas_ProgLo = 0.0
global RexCas_ProgHi = 100.0
global RexCas_ProgPrefix = ""
global RexCas_AnimStart = 0
global RexCas_AnimFrames = 0
global RexCas_Busy = false
global RexCas_UIState
global RexCas_ExpSeqLast
-- functions called before their definition: declared here, else a fresh Max compiles the call as undefined
global RexCas_ScenePacked
global RexCas_VersionText = formattedPrint RexCas_Version format:".2f"
if RexCas_VersionText[RexCas_VersionText.count] == "0" do
    RexCas_VersionText = substring RexCas_VersionText 1 (RexCas_VersionText.count - 1)
global RexCas_ToolName = "RTW Cas Tools v" + RexCas_VersionText
-- Collada by default; a choice made in the Axis mapping list is kept for the Max session
global RexCas_AxisChosen
if RexCas_Axis == undefined or RexCas_AxisChosen != true do RexCas_Axis = 1
if RexCas_Scale == undefined do RexCas_Scale = 1.0
-- material app data slot holding the CAS texture name as written in the file (the material is named after the file)
global RexCas_TexAppData = 7301
-- "Author" of exported files, kept in plugcfg\RexCas.ini so it survives script reloads and Max restarts: the names to
-- pick from (section [Authors]: Count, 1..n), the picked one and whether exports carry it ([Export] Author, AuthorOn)
global RexCas_Ini = (getDir #plugcfg) + "\\RexCas.ini"
global RexCas_Authors = #()
global RexCas_Author = getINISetting RexCas_Ini "Export" "Author"
global RexCas_AuthorOn = (getINISetting RexCas_Ini "Export" "AuthorOn") == "1"
fn RexCas_SaveAuthors =
(
    delIniSetting RexCas_Ini "Authors"
    setINISetting RexCas_Ini "Authors" "Count" (RexCas_Authors.count as string)
    for i = 1 to RexCas_Authors.count do setINISetting RexCas_Ini "Authors" (i as string) RexCas_Authors[i]
)
fn RexCas_LoadAuthors =
(
    RexCas_Authors = #()
    local n = (getINISetting RexCas_Ini "Authors" "Count") as integer
    if n != undefined do for i = 1 to n do
    (
        local s = trimLeft (trimRight (getINISetting RexCas_Ini "Authors" (i as string)))
        if s != "" and findItem RexCas_Authors s == 0 do append RexCas_Authors s
    )
    -- v2.03 kept one typed name: it becomes the first name of the list
    if RexCas_Authors.count == 0 and RexCas_Author != "" do (append RexCas_Authors RexCas_Author; RexCas_SaveAuthors())
    if findItem RexCas_Authors RexCas_Author == 0 do RexCas_Author = if RexCas_Authors.count > 0 then RexCas_Authors[1] else ""
)
RexCas_LoadAuthors()
fn RexCas_ExportAuthor = if RexCas_AuthorOn then RexCas_Author else ""

-- ---------------------------------------------------------------------------------------------------------
-- library
-- ---------------------------------------------------------------------------------------------------------
-- The compiled library is kept for the Max session. With the sources present (src\*.cs) it is compiled in memory and
-- rebuilt whenever one changed (name, size or date), so edits are picked up without restarting Max. Without them
-- (a copy handed out without src\, so the C# is not readable) the precompiled RTWCas.dll next to this script is
-- loaded instead; build it with build_dll.ps1 after changing the sources. Needs one or the other.
fn RexCas_Load force:false =
(
    local srcDir = RexCas_Dir + "src\\"
    local files = getFiles (srcDir + "*.cs")
    if files.count > 0 then
    (
        sort files
        local stamp = ""
        for f in files do stamp += f + "|" + (getFileSize f) as string + "|" + getFileModDate f + "\n"
        if RexCas_Asm != undefined and not force and stamp == RexCas_AsmStamp do return RexCas_Asm
        local prov = dotNetObject "Microsoft.CSharp.CSharpCodeProvider"
        local cp = dotNetObject "System.CodeDom.Compiler.CompilerParameters"
        cp.ReferencedAssemblies.Add "System.dll"
        cp.ReferencedAssemblies.Add "System.Core.dll"
        cp.ReferencedAssemblies.Add "System.Xml.dll"
        cp.ReferencedAssemblies.Add "System.Windows.Forms.dll"
        cp.GenerateInMemory = true
        cp.CompilerOptions = "/optimize+"
        local srcs = dotNet.ValueToDotNetObject files (dotNetClass "System.String[]")
        local res = prov.CompileAssemblyFromFile cp srcs
        if res.Errors.HasErrors do
        (
            local msg = RexCas_ToolName + ": the library failed to compile:\n"
            for i = 0 to res.Errors.Count - 1 do msg += (res.Errors.Item[i].ToString()) + "\n"
            throw msg
        )
        RexCas_Asm = res.CompiledAssembly
        RexCas_AsmStamp = stamp
    )
    else
    (
        local dll = RexCas_Dir + "RTWCas.dll"
        if not (doesFileExist dll) do throw (RexCas_ToolName + ": no library sources (src\\*.cs) or RTWCas.dll found in " + RexCas_Dir)
        local stamp = dll + "|" + (getFileSize dll) as string + "|" + getFileModDate dll
        if RexCas_Asm != undefined and not force and stamp == RexCas_AsmStamp do return RexCas_Asm
        RexCas_Asm = (dotNetClass "System.Reflection.Assembly").LoadFrom dll
        RexCas_AsmStamp = stamp
    )
    RexCas_Asm
)

fn RexCas_New typeName = (RexCas_Load()).CreateInstance ("RTWCas." + typeName)

-- ---------------------------------------------------------------------------------------------------------
-- helpers
-- ---------------------------------------------------------------------------------------------------------
fn RexCas_GetProp obj pkey =
(
    local res = undefined
    local lines = filterString (getUserPropBuffer obj) "\r\n"
    for l in lines while res == undefined do
    (
        local p = findString l "="
        local k = trimRight (trimLeft (if p == undefined then l else substring l 1 (p - 1)))
        if stricmp k pkey == 0 do res = if p == undefined then "" else trimRight (trimLeft (substring l (p + 1) -1))
    )
    res
)

fn RexCas_SetProp obj pkey val =
(
    local ob = ""
    local lines = filterString (getUserPropBuffer obj) "\r\n"
    for l in lines do
    (
        local p = findString l "="
        local k = trimRight (trimLeft (if p == undefined then l else substring l 1 (p - 1)))
        if stricmp k pkey != 0 do ob += l + "\r\n"
    )
    if val != undefined do ob += pkey + " = " + (val as string) + "\r\n"
    setUserPropBuffer obj ob
)

fn RexCas_Flag obj pkey =
(
    local v = RexCas_GetProp obj pkey
    v != undefined and (stricmp v "false") != 0 and v != "0"
)

fn RexCas_Mat a i =
(
    local k = i * 12
    matrix3 [a[k+1], a[k+2], a[k+3]] [a[k+4], a[k+5], a[k+6]] [a[k+7], a[k+8], a[k+9]] [a[k+10], a[k+11], a[k+12]]
)

fn RexCas_PushMat arr m =
(
    for r in #(m.row1, m.row2, m.row3, m.row4) do (append arr r.x; append arr r.y; append arr r.z)
    arr
)

-- A hidden / frozen ancestor excludes its whole rig, even if its children are individually visible.
fn RexCas_Exportable o skipHidden =
(
    while o != undefined do
    (
        if skipHidden and (o.isHiddenInVpt or o.isFrozen) do return false
        o = o.parent
    )
    true
)

fn RexCas_FindRoot skipHidden:false =
(
    for rootName in #("Armature", "Scene_Root", "Scene Root") do
        for o in objects where o.name == rootName and RexCas_Exportable o skipHidden do return o
    undefined
)

-- The root name decides the axis mapping of a scene (as in v1): "Armature" = Collada, "Scene Root" = RTW.
-- Without a root the Axis mapping setting is used.
fn RexCas_SceneAxis skipHidden:false =
(
    local r = RexCas_FindRoot skipHidden:skipHidden
    if r == undefined then RexCas_Axis else if r.name == "Armature" then 1 else 0
)

fn RexCas_RootName axis = if axis == 1 then "Armature" else "Scene Root"

fn RexCas_IsNodeObj o = (isKindOf o Helper) or (isKindOf o BoneGeometry) or (classOf o == Biped_Object)

fn RexCas_IsMeshObj o =
    (isKindOf o GeometryClass) and not (RexCas_IsNodeObj o) and not (isKindOf o TargetObject) and (canConvertTo o TriMeshGeometry)

fn RexCas_Walk o list skipHidden:false =
(
    local kids = for c in (if o == undefined then rootNode.children else o.children) where RexCas_IsNodeObj c and RexCas_Exportable c skipHidden collect c
    for c in kids do (append list c; RexCas_Walk c list skipHidden:skipHidden)
)

fn RexCas_CmpFirst a b = a[1] - b[1]
fn RexCas_CmpTwo a b = if a[1] != b[1] then a[1] - b[1] else a[2] - b[2]

-- Node list in CAS order: the root first, then helpers / bones below it, parents before children.
-- Uses the stored cas_node_index order when every node has one, so skeletons keep their game order.
fn RexCas_CollectNodes root skipHidden:false =
(
    if not (RexCas_Exportable root skipHidden) do return #(undefined)
    local list = #(root)
    RexCas_Walk root list skipHidden:skipHidden
    if list.count > 1 do
    (
        local idx = for i = 2 to list.count collect (local v = RexCas_GetProp list[i] "cas_node_index"; if v == undefined then undefined else v as integer)
        if findItem idx undefined == 0 do
        (
            local pairs = for i = 2 to list.count collect #(idx[i - 1], list[i])
            qsort pairs RexCas_CmpFirst
            local sorted = #(root) + (for p in pairs collect p[2])
            local ok = true
            for i = 2 to sorted.count while ok do
            (
                local p = sorted[i].parent
                if p != undefined and p != root do (local pidx = findItem sorted p; if pidx == 0 or pidx > i do ok = false)
            )
            if ok do list = sorted
        )
    )
    list
)

fn RexCas_NodeName n = if n == undefined then "Scene Root" else n.name

fn RexCas_ParentIndex nodes n =
(
    if n == undefined or n.parent == undefined then 0 else (local k = findItem nodes n.parent; if k > 0 then k - 1 else 0)
)

fn RexCas_ParseVec3 s =
(
    if s == undefined then undefined else
    (
        local p = filterString s " ,;[]\t"
        if p.count != 3 then undefined else [p[1] as float, p[2] as float, p[3] as float]
    )
)

fn RexCas_Join arr sep =
(
    local s = ""
    for i = 1 to arr.count do (if i > 1 do s += sep; s += arr[i] as string)
    s
)

-- Progress dialog (RexCasProgress, defined with the UI). Updates are ignored when it is not open (scripted use).
-- RexCas_ProgressPart maps the 0-100 of a part of a job (one file of a sequence) onto lo..hi of the bar.
fn RexCas_ProgressPart lo hi prefix =
(
    RexCas_ProgLo = lo
    RexCas_ProgHi = hi
    RexCas_ProgPrefix = prefix
)

fn RexCas_ProgressBegin title =
(
    RexCas_ProgPct = -1
    RexCas_ProgText = ""
    RexCas_ProgressPart 0.0 100.0 ""
    if RexCas_NoUI == true do return ok
    try (destroyDialog RexCasProgress) catch ()
    createDialog RexCasProgress style:#(#style_titlebar, #style_border)
    RexCasProgress.title = title
)

fn RexCas_Progress pct msg:undefined =
(
    if RexCasProgress == undefined or not RexCasProgress.open do return ok
    local p = (RexCas_ProgLo + (RexCas_ProgHi - RexCas_ProgLo) * (amax 0 (amin 100 pct)) / 100.0) as integer
    if msg != undefined do msg = RexCas_ProgPrefix + msg
    if msg != undefined and msg != RexCas_ProgText do (RexCas_ProgText = msg; RexCasProgress.lbl.text = msg)
    if p != RexCas_ProgPct do (RexCas_ProgPct = p; RexCasProgress.pb.value = p)
    -- keep Windows from marking Max as not responding (which freezes the dialog) during long runs
    local now = timeStamp()
    if now - RexCas_ProgPump > 100 or now < RexCas_ProgPump do
    (
        RexCas_ProgPump = now
        try (windows.processPostedMessages()) catch ()
    )
)

-- progress of item i (1-based) out of n, spread over p0..p1 percent
fn RexCas_ProgressStep p0 p1 i n msg:undefined = RexCas_Progress (p0 + (p1 - p0) * (i - 1.0) / (amax 1 n)) msg:msg

fn RexCas_ProgressEnd = try (destroyDialog RexCasProgress) catch ()

-- Base pose of a bone in game units: cas_base_pose (v2), else the v1 script's InitialPosition (Max parent space).
fn RexCas_BaseOf n conv =
(
    local b = RexCas_GetProp n "cas_base_pose"
    if b == undefined do
    (
        local ip = RexCas_GetProp n "InitialPosition"
        if ip != undefined do
        (
            local p = filterString ip "%"
            if p.count == 3 do b = conv.GameOffset (p[1] as float) (p[2] as float) (p[3] as float)
        )
    )
    b
)

-- ---------------------------------------------------------------------------------------------------------
-- import
-- ---------------------------------------------------------------------------------------------------------
-- Keys the imported frames on the targets from frame startF on. keepKeys: leave the existing keys (insert / append);
-- offset: world shift of every node below the root (root position sync).
fn RexCas_ApplyAnim im targets startF p0:0 p1:100 keepKeys:false offset:[0, 0, 0] setRange:true =
(
    local nf = im.FrameCount
    if not keepKeys do for t in targets where t != undefined do deleteKeys t #allKeys
    -- targets[1] is the root: not a bone, never animated (its keys, from older imports, are removed)
    if targets.count > 0 and targets[1] != undefined do deleteKeys targets[1] #allKeys
    with animate on
    (
        for fr = 0 to nf - 1 do
        (
            RexCas_ProgressStep p0 p1 (fr + 1) nf msg:("Animation frame " + (fr + 1) as string + " / " + nf as string)
            local w = im.NodeWorldsMax fr
            at time (startF + fr)
            (
                for i = 2 to targets.count where targets[i] != undefined do
                (
                    local m = RexCas_Mat w (i - 1)
                    m.row4 += offset
                    targets[i].transform = m
                )
            )
        )
    )
    if setRange and nf > 1 do animationRange = interval startF (startF + nf - 1)
    nf
)

-- Calls fnc on every keyable leaf controller below ctrl. Position_XYZ / Euler_XYZ keep their keys in
-- sub-controllers but report them as their own too, so only the leaves are visited.
fn RexCas_EachKeyCtrl ctrl fnc =
(
    if ctrl == undefined do return ok
    local subs = #()
    for i = 1 to ctrl.numSubs do
    (
        local sa = getSubAnim ctrl i
        if sa != undefined and sa.controller != undefined do append subs sa.controller
    )
    if subs.count == 0 then (if (numKeys ctrl) >= 0 do fnc ctrl)
    else for c in subs do RexCas_EachKeyCtrl c fnc
)

-- Max adds a key at frame 0 when a controller without keys is first keyed at a later frame: remember the keys
-- before keying, then delete every new key outside the keyed frames.
global RexCas_Snap
fn RexCas_SnapCtrl c = append RexCas_Snap #(c, for k = 1 to numKeys c collect (getKeyTime c k).frame as integer)

fn RexCas_SnapKeys targets =
(
    RexCas_Snap = #()
    for t in targets where t != undefined do RexCas_EachKeyCtrl t.transform.controller RexCas_SnapCtrl
    RexCas_Snap
)

fn RexCas_DropStrayKeys snap f0 f1 =
(
    for e in snap do
    (
        local c = e[1]
        for k = numKeys c to 1 by -1 do
        (
            local f = (getKeyTime c k).frame as integer
            if (f < f0 or f > f1) and findItem e[2] f == 0 do deleteKey c k
        )
    )
)

global RexCas_KeyTimesOut
fn RexCas_CollectKeyTimes c = for k = 1 to numKeys c do appendIfUnique RexCas_KeyTimesOut ((getKeyTime c k).frame as integer)

-- Frames (integers, sorted) that hold a transform key on the node.
fn RexCas_KeyTimes n =
(
    RexCas_KeyTimesOut = #()
    if n != undefined do RexCas_EachKeyCtrl n.transform.controller RexCas_CollectKeyTimes
    sort RexCas_KeyTimesOut
)

global RexCas_ShiftBy = 0
fn RexCas_ShiftCtrl c = moveKeys c RexCas_ShiftBy

-- The game plays animations at 20 frames per second and the tools key one game frame per Max frame, so importing
-- animation keys sets the scene to 20 FPS. Max keeps keys at their time in seconds when the frame rate changes:
-- the transform keys already in the scene are rescaled so they keep their frame numbers (they are game frames too).
-- Returns a note for the result text, "" when the scene runs at 20 FPS already.
global RexCas_GameFps = 20
global RexCas_TimeScale = 1.0
fn RexCas_ScaleCtrl c =
(
    local n = numKeys c
    -- move the keys from the far end on, so a key never passes the next one
    if RexCas_TimeScale > 1.0 then for k = n to 1 by -1 do moveKey c k ((getKeyTime c k) * (RexCas_TimeScale - 1.0))
    else for k = 1 to n do moveKey c k ((getKeyTime c k) * (RexCas_TimeScale - 1.0))
)

fn RexCas_UseGameFps =
(
    local was = frameRate
    if was == RexCas_GameFps do return ""
    RexCas_TimeScale = was as float / RexCas_GameFps
    for o in objects do RexCas_EachKeyCtrl o.transform.controller RexCas_ScaleCtrl
    local r = animationRange
    local t = sliderTime
    frameRate = RexCas_GameFps
    local r0 = r.start * RexCas_TimeScale
    local r1 = r.end * RexCas_TimeScale
    if r1 > r0 do animationRange = interval r0 r1
    sliderTime = t * RexCas_TimeScale
    "Scene frame rate set to " + RexCas_GameFps as string + " FPS (was " + was as string + "), the rate the game plays animations at; existing keys keep their frame numbers."
)

-- Top-level bones: the nodes linked straight to the root, which carry the movement of the skeleton.
fn RexCas_TopIndices targets = for i = 2 to targets.count where targets[i] != undefined and (targets[i].parent == targets[1] or targets[i].parent == undefined) collect i

-- Only CAS materials with a texture become a Max material, named after the texture name in the CAS without its
-- folder (e.g. ##water.tga.dds). Untextured ones return undefined.
fn RexCas_MakeMaterial im m =
(
    local tex = im.MaterialTexture m
    if tex == "" do return undefined
    local p = im.MaterialTexturePath m
    local mat = StandardMaterial name:(filenameFromPath (substituteString tex "/" "\\"))
    setAppData mat RexCas_TexAppData tex
    local v = im.MaterialValues m
    mat.adLock = false
    mat.opacity = v[1] * 100.0
    mat.ambient = color (v[2] * 255) (v[3] * 255) (v[4] * 255)
    mat.diffuse = color (v[5] * 255) (v[6] * 255) (v[7] * 255)
    mat.selfIllumColor = color (v[8] * 255) (v[9] * 255) (v[10] * 255) -- kept for export, not shown in the viewport
    mat.specular = color (v[11] * 255) (v[12] * 255) (v[13] * 255)
    mat.glossiness = amax 0.0 (amin 100.0 (v[14] * 100.0))
    mat.twoSided = not (im.MaterialCull m)
    if p != "" then
    (
        mat.diffuseMap = Bitmaptexture filename:p
        showTextureMap mat true
    )
    else format "%: texture not found: %\n" RexCas_ToolName tex
    mat
)

-- Alpha meshes blend with the texture's alpha channel: they get a copy of their material with that alpha as the
-- opacity map, so the viewport shows the transparency. Opaque meshes keep the original (their texture alpha is
-- team colour / shine). Both export as one CAS material (the exporter merges equal materials).
fn RexCas_AlphaMaterial mat cache m =
(
    if cache[m + 1] != undefined then cache[m + 1]
    else if classOf mat != StandardMaterial or classOf mat.diffuseMap != Bitmaptexture or mat.diffuseMap.filename == "" then mat
    else
    (
        local a = copy mat
        a.name = mat.name + " (alpha)"
        local t = getAppData mat RexCas_TexAppData
        if t != undefined do setAppData a RexCas_TexAppData t
        a.opacityMap = Bitmaptexture filename:mat.diffuseMap.filename monoOutput:1
        showTextureMap a true
        cache[m + 1] = a
        a
    )
)

fn RexCas_BuildMesh im =
(
    local v = im.MVerts
    local f = im.MFaces
    local nv = v.count / 3
    local nf = f.count / 3
    local va = for i = 1 to nv collect [v[i*3-2], v[i*3-1], v[i*3]]
    local fa = for i = 1 to nf collect [f[i*3-2], f[i*3-1], f[i*3]]
    local m = mesh vertices:va faces:fa
    m.name = im.MName
    local sg = im.MSmooth
    for i = 1 to nf do
    (
        setFaceSmoothGroup m i sg[i]
        setEdgeVis m i 1 true; setEdgeVis m i 2 true; setEdgeVis m i 3 true
    )
    local tv = im.MTVerts
    local tf = im.MTFaces
    if tv != undefined do
    (
        local nt = tv.count / 3
        setNumTVerts m nt
        for i = 1 to nt do setTVert m i [tv[i*3-2], tv[i*3-1], 0]
        buildTVFaces m
        for i = 1 to nf do setTVFace m i tf[i*3-2] tf[i*3-1] tf[i*3]
    )
    local c = im.MColors
    if c != undefined do
    (
        local nc = c.count / 4
        local anyAlpha = false
        local anyTint = false
        setNumCPVVerts m nc
        for i = 1 to nc do
        (
            setVertColor m i (color c[i*4-3] c[i*4-2] c[i*4-1])
            if c[i*4] < 0.999 do anyAlpha = true
            if c[i*4-3] < 255 or c[i*4-2] < 255 or c[i*4-1] < 255 do anyTint = true
        )
        -- show the colours (or, when they are all white, the vertex alpha) in the viewport; plain white opaque
        -- colours keep the textured view. Toggle per object in Object Properties > Display Properties.
        if anyTint or anyAlpha do
        (
            m.showVertexColors = true
            m.vertexColorsShaded = true
            m.vertexColorType = if anyTint then #color else #alpha
        )
        buildVCFaces m
        for i = 1 to nf do setVCFace m i tf[i*3-2] tf[i*3-1] tf[i*3]
        if anyAlpha do
        (
            meshop.setMapSupport m -2 true
            meshop.setNumMapVerts m -2 nc
            for i = 1 to nc do meshop.setMapVert m -2 i [c[i*4], c[i*4], c[i*4]]
            for i = 1 to nf do meshop.setMapFace m -2 i [tf[i*3-2], tf[i*3-1], tf[i*3]]
        )
    )
    update m
    m
)

-- Stores the CAS normals (one per face corner) as explicit normals, then collapses them into the meshes. Meshes whose
-- smoothing groups already give these normals keep plain smoothing groups instead, so they stay re-smoothable.
-- One Edit_Normals instance serves all meshes, since each Modify panel switch costs far more than the normals.
fn RexCas_SetNormals objs nrms p0:0 p1:100 =
(
    if objs.count == 0 do return ok
    max modify mode
    select objs
    local en = Edit_Normals()
    modPanel.addModToSelection en ui:on
    local plain = #()
    for i = 1 to objs.count do
    (
        local o = objs[i]
        RexCas_ProgressStep p0 p1 i objs.count msg:("Normals: " + o.name)
        local nrm = nrms[i]
        local nf = getNumFaces o.mesh
        local ids = #()
        local want = #()
        local split = false
        for f = 1 to nf do for c = 1 to 3 do
        (
            local id = en.GetNormalID f c node:o
            local k = ((f - 1) * 3 + c) * 3
            local n = [nrm[k - 2], nrm[k - 1], nrm[k]]
            append ids id
            local w = want[id]
            if w == undefined then want[id] = n else if not split and (distance w n) > 0.0001 do split = true
        )
        -- smoothing groups that already give the CAS normals stay in charge (no explicit normals), so the mesh can
        -- still be re-smoothed (Smooth modifier, smoothing groups); explicit normals would override them
        local bySmoothing = not split
        local why = if split then "faces sharing a smoothed vertex need different normals" else ""
        if bySmoothing do try
        (
            try (en.RecomputeNormals node:o) catch ()
            for id = 1 to want.count while bySmoothing do
                if want[id] != undefined do
                (
                    local d = dot (normalize (en.GetNormal id node:o)) want[id]
                    if d < 0.9995 do (bySmoothing = false; why = "smoothing groups give a normal " + (formattedPrint (acos (amax -1.0 (amin 1.0 d))) format:".1f") + " degrees off")
                )
        )
        catch (bySmoothing = false; why = "reading the normals failed: " + (getCurrentException()))
        if not bySmoothing do format "%: %: explicit normals (%)\n" RexCas_ToolName o.name why
        if split then
        (
            -- corners sharing a Max normal need different normals: give every corner its own
            en.Break selection:#{1..(en.GetNumNormals node:o)} node:o
            for f = 1 to nf do for c = 1 to 3 do
            (
                local k = ((f - 1) * 3 + c) * 3
                en.SetNormal (en.GetNormalID f c node:o) [nrm[k - 2], nrm[k - 1], nrm[k]] node:o
            )
        )
        else if not bySmoothing do for id = 1 to want.count where want[id] != undefined do en.SetNormal id want[id] node:o
        if not bySmoothing do en.MakeExplicit selection:#{1..(en.GetNumNormals node:o)} node:o
        append plain bySmoothing
    )
    max create mode
    clearSelection()
    -- a collapsed Edit_Normals leaves specified normals behind even without explicit ones, which lock the shading
    -- (smoothing group changes are ignored), so meshes that need nothing beyond their smoothing groups drop it
    local nPlain = 0
    for i = 1 to objs.count do
    (
        if plain[i] do (deleteModifier objs[i] en; nPlain += 1)
        collapseStack objs[i]
    )
    format "%: normals: % mesh(es) by smoothing groups, % with explicit normals\n" RexCas_ToolName nPlain (objs.count - nPlain)
)

-- Union-find helpers for RexCas_AutoSmooth. Top-level on purpose: MAXScript nested fns can't reference
-- the enclosing function's locals, and that includes sibling nested fns.
fn RexCas_UfFind par i = (local r = i; while par[r] != r do r = par[r]; r)
fn RexCas_UfUnion par a b = (local ra = RexCas_UfFind par a; local rb = RexCas_UfFind par b; if ra != rb do par[ra] = rb)

-- Recomputes smoothing groups on a standalone Mesh snapshot by face-normal angle, like the old Smooth
-- modifier's "Auto Smooth" button: faces across an edge within thresholdDeg of each other share a
-- smoothing group (soft edge), faces further apart get different groups (hard edge). Only ever runs on a
-- temporary export snapshot (see RexCas_DoExportModel), never the real scene object, so it can't disturb
-- whatever smoothing groups the artist already has in their own modifier stack.
fn RexCas_AutoSmooth tm thresholdDeg =
(
    local nf = getNumFaces tm
    if nf == 0 do return ok
    local nv = getNumVerts tm
    local cosThresh = cos thresholdDeg
    local fnorms = for f = 1 to nf collect (getFaceNormal tm f)
    local faceVerts = for f = 1 to nf collect
    (
        local fc = getFace tm f
        #(fc.x as integer, fc.y as integer, fc.z as integer)
    )
    local vertFaces = for i = 1 to nv collect #()
    for f = 1 to nf do for v in faceVerts[f] do append vertFaces[v] f

    -- union-find: faces merge into one smoothing cluster across any edge within the angle threshold
    local parent = for i = 1 to nf collect i
    -- faces across a hard edge (over threshold) still need different bits where they actually touch
    local hardNeighbors = for i = 1 to nf collect #()
    for f = 1 to nf do
    (
        local vi = faceVerts[f]
        for e = 1 to 3 do
        (
            local a = vi[e]
            local b = vi[(mod e 3) + 1]
            for g in vertFaces[a] where g != f and (findItem vertFaces[b] g) > 0 do
            (
                if (dot fnorms[f] fnorms[g]) >= cosThresh then RexCas_UfUnion parent f g
                else (appendIfUnique hardNeighbors[f] g; appendIfUnique hardNeighbors[g] f)
            )
        )
    )

    -- one smoothing-group bit per cluster, picking the lowest bit not already used by a hard-edge
    -- neighbour cluster seen so far (bits are safely reused far apart, since only adjacent faces matter)
    local clusterBit = #()
    for f = 1 to nf do
    (
        local r = RexCas_UfFind parent f
        if clusterBit[r] == undefined do
        (
            local taken = #{}
            for g in hardNeighbors[f] do
            (
                local rg = RexCas_UfFind parent g
                if clusterBit[rg] != undefined do taken[clusterBit[rg]] = true
            )
            local sgBit = 1
            while taken[sgBit] and sgBit < 31 do sgBit += 1
            clusterBit[r] = sgBit
        )
        setFaceSmoothGroup tm f ((2 ^ (clusterBit[r] - 1)) as integer)
    )
    ok
)

-- Final normals per face corner of world-space snapshots (explicit normals included, which getFaceRNormals ignores).
fn RexCas_GetNormals tms p0:0 p1:100 =
(
    local res = #()
    if tms.count == 0 do return res
    local tmps = for tm in tms collect (mesh mesh:tm)
    try
    (
        max modify mode
        select tmps
        local en = Edit_Normals()
        modPanel.addModToSelection en ui:on
        res = for i = 1 to tmps.count collect
        (
            RexCas_ProgressStep p0 p1 i tmps.count msg:"Reading normals"
            local o = tmps[i]
            local a = #()
            for f = 1 to tms[i].numfaces do for c = 1 to 3 do
            (
                local n = en.GetNormal (en.GetNormalID f c node:o) node:o
                append a n.x; append a n.y; append a n.z
            )
            a
        )
    )
    catch
    (
        format "%: reading normals through Edit_Normals failed (%), using smoothing groups\n" RexCas_ToolName (getCurrentException())
        res = for tm in tms collect
        (
            local a = #()
            for f = 1 to tm.numfaces do for n in (meshop.getFaceRNormals tm f) do (append a n.x; append a n.y; append a n.z)
            a
        )
    )
    max create mode
    delete tmps
    res
)

-- Sets the weights of skin vertex v to exactly the bone ids / weights given. ReplaceVertexWeights alone can leave
-- envelope weights of other bones on a vertex in older Max releases (seen in 3ds Max 2015), so when the vertex still
-- has influences of other bones they are cleared without normalizing and the given weights are written directly.
fn RexCas_SetSkinVertex sk v ids ws =
(
    skinOps.ReplaceVertexWeights sk v ids ws
    local extra = false
    for j = 1 to skinOps.GetVertexWeightCount sk v while not extra do
        if (skinOps.GetVertexWeight sk v j) > 0.0001 and findItem ids (skinOps.GetVertexWeightBoneID sk v j) == 0 do extra = true
    if extra do
    (
        local cur = for j = 1 to skinOps.GetVertexWeightCount sk v collect skinOps.GetVertexWeightBoneID sk v j
        skinOps.unNormalizeVertex sk v true
        for b in cur where findItem ids b == 0 do skinOps.SetVertexWeights sk v b 0.0
        for k = 1 to ids.count do skinOps.SetVertexWeights sk v ids[k] ws[k]
        skinOps.unNormalizeVertex sk v false
    )
)

-- sd = #(bones, counts, nodes, weights) from the importer
fn RexCas_SkinMesh obj sd nodes =
(
    local boneList = sd[1]
    local counts = sd[2]
    local sn = sd[3]
    local sw = sd[4]
    max modify mode
    select obj
    local sk = Skin()
    addModifier obj sk
    modPanel.setCurrentObject sk
    local idOf = #()
    for k = 1 to boneList.count do
    (
        skinOps.addBone sk nodes[boneList[k] + 1] (if k == boneList.count then 1 else 0)
        idOf[boneList[k] + 1] = k
    )
    -- evaluate the stack so the Skin modifier knows its vertices (scene redraw is off during import)
    classOf obj
    local ofs = 0
    for v = 1 to counts.count do
    (
        local n = counts[v]
        local ids = for j = 1 to n collect idOf[sn[ofs + j] + 1]
        local ws = for j = 1 to n collect sw[ofs + j]
        RexCas_SetSkinVertex sk v ids ws
        ofs += n
    )
    sk
)

-- Collada scenes: a rigid mesh is skinned 100% to its one bone, so it follows the Armature like the skinned meshes.
-- Never called for the root (meshes on it are only linked to it).
fn RexCas_SkinRigid obj boneNode =
(
    max modify mode
    select obj
    local sk = Skin()
    addModifier obj sk
    modPanel.setCurrentObject sk
    skinOps.addBone sk boneNode 1
    classOf obj
    for v = 1 to skinOps.GetNumberVertices sk do RexCas_SetSkinVertex sk v #(1) #(1.0)
    sk
)

-- The node index (0-based) when every vertex of the Skin modifier follows one node fully, else -1.
fn RexCas_SkinSingleNode sk nodes =
(
    local bone = undefined
    local single = true
    for v = 1 to skinOps.GetNumberVertices sk while single do
    (
        local cnt = skinOps.GetVertexWeightCount sk v
        local b = undefined
        for j = 1 to cnt where (skinOps.GetVertexWeight sk v j) > 0.0001 do
            if b == undefined then b = skinOps.GetVertexWeightBoneID sk v j else single = false
        if b == undefined then single = false
        else if bone == undefined then bone = b
        else if b != bone do single = false
    )
    if not single or bone == undefined then -1 else
    (
        local bn = skinOps.GetBoneName sk bone 1
        local k = 0
        for i = 1 to nodes.count while k == 0 do if nodes[i] != undefined and nodes[i].name == bn do k = i
        k - 1
    )
)

-- Imports a CAS model: nodes become Dummy helpers under "Scene Root", meshes are linked / skinned to them.
-- A file with no nodes besides its root imports as plain meshes, without a root (export adds the file's root
-- again). The root is not a bone: never skinned to, never keyed.
fn RexCas_DoImportModel fpath importAnim keepNormals =
(
    RexCas_Progress 0 msg:"Reading file"
    local im = RexCas_New "MaxImporter"
    im.Load fpath RexCas_Axis RexCas_Scale
    sliderTime = 0f
    local nodes = #()
    local hasRoot = im.NodeCount > 1
    local w0 = im.NodeWorldsMax 0
    local bsz = 0.03 * RexCas_Scale
    if hasRoot do for i = 0 to im.NodeCount - 1 do
    (
        RexCas_ProgressStep 2 10 (i + 1) im.NodeCount msg:"Creating nodes"
        local d = Dummy name:(if i == 0 then RexCas_RootName RexCas_Axis else im.NodeName i) boxsize:[bsz, bsz, bsz]
        d.transform = RexCas_Mat w0 i
        local p = im.NodeParent i
        if p >= 0 do d.parent = nodes[p + 1]
        RexCas_SetProp d "cas_node_index" i
        RexCas_SetProp d "cas_base_pose" (im.NodeBasePose i)
        local pr = im.NodeProps i
        if pr != "" do RexCas_SetProp d "cas_props" pr
        append nodes d
    )
    local nkeys = 1
    local fpsNote = ""
    if importAnim and im.FrameCount > 1 and nodes.count > 0 do
    (
        fpsNote = RexCas_UseGameFps()
        nkeys = RexCas_ApplyAnim im nodes 0 p0:10 p1:25
    )
    sliderTime = 0f

    local mats = for m = 0 to im.MaterialCount - 1 collect
    (
        RexCas_ProgressStep 25 28 (m + 1) im.MaterialCount msg:"Materials"
        RexCas_MakeMaterial im m
    )
    local alphaMats = #()
    local objs = #()
    local nrms = #()
    local skinData = #()
    local rigidBone = #()
    for i = 0 to im.MeshCount - 1 do
    (
        RexCas_ProgressStep 28 50 (i + 1) im.MeshCount msg:("Mesh " + (i + 1) as string + " / " + im.MeshCount as string)
        im.PrepareMesh i
        local obj = RexCas_BuildMesh im
        append nrms im.MNormals
        if im.MMtrl >= 0 and im.MMtrl < mats.count and mats[im.MMtrl + 1] != undefined do
            obj.material = if im.MAlpha then RexCas_AlphaMaterial mats[im.MMtrl + 1] alphaMats im.MMtrl else mats[im.MMtrl + 1]
        RexCas_SetProp obj "cas_mesh_index" i
        if im.MAlpha do RexCas_SetProp obj "cas_alpha" "true"
        if im.MProps != "" do RexCas_SetProp obj "cas_props" im.MProps
        if im.MGroup != "" do RexCas_SetProp obj "cas_group" im.MGroup
        if im.MKind == "rigid" then
        (
            obj.transform = RexCas_Mat im.MTM 0
            local bn = if im.MNode >= 0 and im.MNode < nodes.count then nodes[im.MNode + 1] else undefined
            if RexCas_Axis == 1 and nodes.count > 0 then
            (
                -- Collada: every mesh lives under the Armature and is skinned, rigid ones to their one bone;
                -- those on the root itself (not a bone) are only linked to it
                obj.parent = nodes[1]
                append rigidBone (if bn == undefined or bn == nodes[1] then undefined else bn)
            )
            else
            (
                if bn != undefined do obj.parent = bn
                append rigidBone undefined
            )
            append skinData undefined
        )
        else if nodes.count == 0 then
        (
            -- root-only file: everything follows the root, so a plain mesh
            append rigidBone undefined
            append skinData undefined
        )
        else
        (
            obj.parent = nodes[1]
            append rigidBone undefined
            append skinData #(im.MSkinBones, im.MSkinCounts, im.MSkinNodes, im.MSkinWeights)
        )
        append objs obj
    )
    if keepNormals do RexCas_SetNormals objs nrms p0:50 p1:75
    for i = 1 to objs.count where skinData[i] != undefined or rigidBone[i] != undefined do
    (
        RexCas_ProgressStep 75 100 i objs.count msg:("Skin: " + objs[i].name)
        if skinData[i] != undefined then RexCas_SkinMesh objs[i] skinData[i] nodes
        else RexCas_SkinRigid objs[i] rigidBone[i]
    )
    RexCas_Progress 100 msg:"Done"
    -- units (skinned) animate with the packed format, engines / buildings with scene CAS animations
    if nodes.count > 0 do
        RexCas_SetProp nodes[1] "cas_anim_format" (if (for d in skinData where d != undefined collect d).count > 0 then "packed" else "scene")
    max create mode
    clearSelection()
    local nmats = (for m in mats where m != undefined collect m).count
    local s = "Imported " + (filenameFromPath fpath) + ": " + nodes.count as string + " nodes, " + objs.count as string + " meshes, " + nmats as string + " materials"
    if nkeys > 1 do s += ", " + nkeys as string + " animation frames"
    if im.Warnings != "" do s += "\n\nWarnings:\n" + im.Warnings
    if fpsNote != "" do s += "\n\n" + fpsNote
    s
)

-- Imports an animation onto the scene. Scene CAS animations are matched by node name; packed animations
-- (no names) are applied to the scene skeleton in node order.
-- place: #replace (delete the keys, start at startF), #insert (before the existing keys, which move later) or
-- #append (after the last key). syncPos: insert / append keep the skeleton moving on from where the other part
-- stops (horizontal offset of the top-level bones). tcb: TCB rotation controllers instead of Euler XYZ (replace only).
fn RexCas_DoImportAnim fpath startF place syncPos tcb =
(
    -- before anything reads frames: startF and the existing keys are frame numbers at 20 FPS
    local fpsNote = RexCas_UseGameFps()
    RexCas_Progress 0 msg:"Reading file"
    local im = RexCas_New "MaxImporter"
    local root = RexCas_FindRoot()
    local axis = RexCas_SceneAxis()
    local packed = im.IsPackedPath fpath
    local targets
    local missing = #()
    if packed then
    (
        local nodes = RexCas_CollectNodes root
        if nodes.count < 2 do throw "Packed animations need a skeleton in the scene: import the unit model first."
        local names = for n in nodes collect RexCas_NodeName n
        local parents = for n in nodes collect RexCas_ParentIndex nodes n
        local worlds = #()
        local base = #()
        local hasBase = #()
        at time startF (for n in nodes do RexCas_PushMat worlds (if n == undefined then (matrix3 1) else n.transform))
        local conv = RexCas_New "MaxExporter"
        conv.Begin axis RexCas_Scale 0.05
        for n in nodes do
        (
            local b = if n == undefined then undefined else RexCas_ParseVec3 (RexCas_BaseOf n conv)
            if b == undefined then (append base 0.0; append base 0.0; append base 0.0; append hasBase 0)
            else (append base b.x; append base b.y; append base b.z; append hasBase 1)
        )
        im.LoadPackedWithSkeleton fpath names parents worlds base hasBase axis RexCas_Scale
        targets = nodes
    )
    else
    (
        im.Load fpath axis RexCas_Scale
        targets = for i = 0 to im.NodeCount - 1 collect
        (
            local nm = im.NodeName i
            local t = if i == 0 and root != undefined then root else getNodeByName nm exact:true
            if t == undefined do append missing nm
            t
        )
    )
    local nf = im.FrameCount

    -- frames that already hold keys
    local first = undefined
    local last = undefined
    -- the root is never keyed, so its (old) keys don't count
    if place != #replace do for t in targets where t != undefined and t != targets[1] do
    (
        local kt = RexCas_KeyTimes t
        if kt.count > 0 do
        (
            if first == undefined or kt[1] < first do first = kt[1]
            if last == undefined or kt[kt.count] > last do last = kt[kt.count]
        )
    )
    if first == undefined do place = #replace

    local tops = RexCas_TopIndices targets
    local s = startF
    local offset = [0, 0, 0]
    case place of
    (
        #append:
        (
            s = last + 1
            if syncPos and tops.count > 0 do
            (
                local k = tops[1]
                local was = (at time last targets[k].transform).row4
                local now = (RexCas_Mat (im.NodeWorldsMax 0) (k - 1)).row4
                offset = [was.x - now.x, was.y - now.y, 0]
            )
        )
        #insert:
        (
            s = first
            RexCas_ShiftBy = nf
            for t in targets where t != undefined do RexCas_EachKeyCtrl t.transform.controller RexCas_ShiftCtrl
        )
        default:
        (
            for t in targets where t != undefined and t != targets[1] do
            (
                deleteKeys t #allKeys
                try (t.rotation.controller = if tcb then TCB_Rotation() else Euler_XYZ()) catch ()
            )
        )
    )

    if place == #replace do for t in targets where t != undefined do deleteKeys t #allKeys
    local snap = RexCas_SnapKeys targets
    RexCas_ApplyAnim im targets s p0:10 p1:95 keepKeys:true offset:offset setRange:false
    RexCas_DropStrayKeys snap s (s + nf - 1)

    if place == #insert and syncPos and tops.count > 0 do
    (
        -- move the existing (now later) keys so they go on from the end of the inserted animation
        local k = tops[1]
        local endPos = (at time (s + nf - 1) targets[k].transform).row4
        local oldPos = (at time (s + nf) targets[k].transform).row4
        local d = [endPos.x - oldPos.x, endPos.y - oldPos.y, 0]
        with animate on for i in tops do
        (
            local b = targets[i]
            for f in (RexCas_KeyTimes b) where f >= s + nf do at time f (b.pos = b.pos + d)
        )
    )

    local r0 = if place == #replace then s else amin s first
    local r1 = if place == #replace then s + nf - 1 else amax (s + nf - 1) (last + (if place == #insert then nf else 0))
    if r1 > r0 do animationRange = interval r0 r1
    if targets[1] != undefined do RexCas_SetProp targets[1] "cas_anim_format" (if packed then "packed" else "scene")
    sliderTime = s
    RexCas_AnimStart = s
    RexCas_AnimFrames = nf
    RexCas_Progress 100 msg:"Done"
    local res = "Imported " + (filenameFromPath fpath) + ": " + nf as string + " frames at frame " + s as string
    if place != #replace do res += " (" + (place as string) + ")"
    if im.Note != "" do res += "\n" + im.Note
    if missing.count > 0 do res += "\n\nNodes not found in the scene:\n" + (RexCas_Join missing ", ")
    if im.Warnings != "" do res += "\n\nWarnings:\n" + im.Warnings
    if fpsNote != "" do res += "\n\n" + fpsNote
    res
)

-- Imports the files one after another, each starting on the frame after the previous one ends. place: #replace (the
-- first file replaces the keys at startF, the others follow it), #append (all after the existing keys) or #insert
-- (the whole sequence in front of them; the files go in last first, so they end up in order). syncPos: every join
-- (between the files and with the existing keys) keeps the skeleton moving on without a jump.
fn RexCas_DoImportAnimSequence files startF place syncPos tcb =
(
    -- set here, so the note is not repeated per file
    local fpsNote = RexCas_UseGameFps()
    local n = files.count
    local frames = #()
    local notes = #()
    local problems = ""
    local seqStart = undefined
    for k = 1 to n do
    (
        local i = if place == #insert then n + 1 - k else k
        local f = files[i]
        RexCas_ProgressPart (100.0 * (k - 1) / n) (100.0 * k / n) ("File " + k as string + " / " + n as string + ": ")
        local pl = if place == #replace and k > 1 then #append else place
        local r = undefined
        local err = undefined
        try (r = RexCas_DoImportAnim f startF pl syncPos tcb) catch (err = (getCurrentException()) as string)
        if err != undefined do
        (
            if matchPattern err pattern:"-- Runtime error: *" do err = substring err 19 -1
            local done = if k == 1 then "nothing was imported" else (k - 1) as string + " of the " + n as string + " files were imported"
            throw ("Sequence import stopped at " + (filenameFromPath f) + " (" + done + "):\n" + err)
        )
        frames[i] = RexCas_AnimFrames
        -- the frame the sequence starts at: that of the first file (#insert: every file goes in at the same frame)
        if k == 1 or place == #insert do seqStart = RexCas_AnimStart
        local p = findString r "\n\n"
        local head = if p == undefined then r else substring r 1 (p - 1)
        local nl = findString head "\n"
        notes[i] = if nl == undefined then "" else substring head (nl + 1) -1
        if p != undefined do problems += "\n\n" + (filenameFromPath f) + ":" + substring r (p + 1) -1
    )
    RexCas_ProgressPart 0.0 100.0 ""
    sliderTime = seqStart
    local total = 0
    for nf in frames do total += nf
    local res = "Imported a sequence of " + n as string + " animations: frames " + seqStart as string + "-" + (seqStart + total - 1) as string
    if place != #replace do res += " (" + (place as string) + ")"
    local s = seqStart
    local rows = ""
    for i = 1 to n do
    (
        res += "\n  " + i as string + ". " + (filenameFromPath files[i]) + ": " + frames[i] as string + " frames at frame " + s as string
        if notes[i] != "" do res += " - " + notes[i]
        rows += s as string + "\t" + (s + frames[i] - 1) as string + "\t" + (getFilenameFile files[i]) + "\n"
        s += frames[i]
    )
    -- the export sequence dialog starts with these files (their frames and names) while the range stays the same
    RexCas_ExpSeqLast = #(maxFilePath + maxFileName, animationRange.start.frame as integer, animationRange.end.frame as integer, rows)
    res += problems
    if fpsNote != "" do res += "\n\n" + fpsNote
    res
)

-- ---------------------------------------------------------------------------------------------------------
-- export
-- ---------------------------------------------------------------------------------------------------------
-- noTrans: no translation keys for any bone below the top level (v1's "Force no translations").
fn RexCas_AddNodes ex nodes noTrans:false =
(
    for i = 1 to nodes.count do
    (
        local n = nodes[i]
        local props = ""
        local trans = 0
        local base = ""
        if n != undefined do
        (
            local p = RexCas_GetProp n "cas_props"
            if p != undefined do props = p
            if RexCas_Flag n "ForcePosition" then trans = 1 else if RexCas_Flag n "SkipPosition" do trans = 2
            if noTrans and i > 1 and (RexCas_ParentIndex nodes n) != 0 do trans = 2
            local b = RexCas_BaseOf n ex
            if b != undefined do base = b
        )
        -- the game's root node is always "Scene Root", whatever it is called in Max
        ex.AddNode (if i == 1 then "Scene Root" else n.name) (if i == 1 then 0 else RexCas_ParentIndex nodes n) props trans base
    )
)

fn RexCas_AddFrame ex nodes t =
(
    local arr = #()
    at time t (for n in nodes do RexCas_PushMat arr (if n == undefined then (matrix3 1) else n.transform))
    ex.AddFrame arr
)

fn RexCas_MaterialIndex ex mat cache =
(
    local k = findItem cache[1] mat
    if k > 0 then cache[2][k] else
    (
        local tex = ""
        local vals = #(1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        local cull = true
        if mat != undefined do
        (
            if classOf mat == StandardMaterial do
            (
                local a = mat.ambient
                local d = mat.diffuse
                local s = mat.selfIllumColor
                local sp = mat.specular
                vals = #(mat.opacity / 100.0, a.r / 255.0, a.g / 255.0, a.b / 255.0, d.r / 255.0, d.g / 255.0, d.b / 255.0,
                         s.r / 255.0, s.g / 255.0, s.b / 255.0, sp.r / 255.0, sp.g / 255.0, sp.b / 255.0, mat.glossiness / 100.0)
                cull = not mat.twoSided
            )
            if (isProperty mat #twoSided) do cull = not mat.twoSided
            local maps = getClassInstances Bitmaptexture target:mat
            for bm in maps while tex == "" do if bm.filename != undefined and bm.filename != "" do tex = ex.TextureNameOf bm.filename
            if tex == "" do (local t = getAppData mat RexCas_TexAppData; if t != undefined do tex = t)
            if tex == "" and (matchPattern mat.name pattern:"*.tga") do tex = mat.name
        )
        local idx = ex.AddMaterial tex vals cull
        append cache[1] mat
        append cache[2] idx
        idx
    )
)

fn RexCas_SendMesh ex obj tm nrm nodes skinMode cache warnings skipHidden:false =
(
    local nv = tm.numverts
    local nf = tm.numfaces

    local sk = undefined
    for m in obj.modifiers where classOf m == Skin do sk = m
    local kind = 0
    local nidx = -1
    -- skinned to one bone only (Collada rigid meshes): a rigid mesh of that bone in engine / building scenes;
    -- unit models keep their meshes flexi.
    if sk != undefined and not (RexCas_ScenePacked skipHidden:skipHidden) do
    (
        max modify mode
        select obj
        modPanel.setCurrentObject sk
        nidx = RexCas_SkinSingleNode sk nodes
        if nidx >= 0 do sk = undefined
    )
    if sk != undefined do
    (
        -- 3: the library picks flexi or weighted from the weights
        kind = case skinMode of
        (
            #flexi: 1
            #weighted: 2
            default: 3
        )
    )
    if kind == 0 and nidx < 0 do (nidx = 0; local k = findItem nodes obj.parent; if k > 0 do nidx = k - 1)
    local props = RexCas_GetProp obj "cas_props"
    local grp = RexCas_GetProp obj "cas_group"
    ex.MeshBegin obj.name (if props == undefined then "" else props) (if grp == undefined then "" else grp) kind nidx (RexCas_Flag obj "cas_alpha")

    local verts = #()
    for i = 1 to nv do (local p = getVert tm i; append verts p.x; append verts p.y; append verts p.z)
    local faces = #()
    for i = 1 to nf do
    (
        local fc = getFace tm i
        append faces (fc.x as integer); append faces (fc.y as integer); append faces (fc.z as integer)
    )
    ex.MeshGeometry verts faces
    ex.MeshNormals nrm

    if getNumTVerts tm == 0 do append warnings (obj.name + ": has no texture coordinates")
    if getNumTVerts tm > 0 do
    (
        local tv = #()
        for i = 1 to getNumTVerts tm do (local p = getTVert tm i; append tv p.x; append tv p.y; append tv p.z)
        local tf = #()
        for i = 1 to nf do (local p = getTVFace tm i; append tf (p.x as integer); append tf (p.y as integer); append tf (p.z as integer))
        ex.MeshUV tv tf
    )

    -- colours from the vertex colour channel (map 0), alpha from the alpha channel (map -2); either may exist
    -- alone (e.g. only alpha painted), the missing one exports as white / opaque
    local hasC = getNumCPVVerts tm > 0
    local hasA = meshop.getMapSupport tm -2
    if hasC or hasA do
    (
        local cols = #()
        local cf = #()
        for i = 1 to nf do
        (
            local vf = if hasC then getVCFace tm i else undefined
            local af = if hasA then meshop.getMapFace tm -2 i else undefined
            for k = 1 to 3 do
            (
                local c = if hasC then getVertColor tm (vf[k] as integer) else white
                local a = if hasA then (meshop.getMapVert tm -2 (af[k] as integer)).x else 1.0
                append cols c.r; append cols c.g; append cols c.b; append cols a
                append cf ((i - 1) * 3 + k)
            )
        )
        ex.MeshColors cols cf
    )

    local mat = obj.material
    local idCache = #()
    local fm = for i = 1 to nf collect
    (
        local id = getFaceMatID tm i
        if idCache[id] == undefined do
        (
            local sub = mat
            if classOf mat == Multimaterial do
            (
                local j = findItem mat.materialIDList id
                sub = if j > 0 then mat.materialList[j] else if mat.materialList.count > 0 then mat.materialList[(mod (id - 1) mat.materialList.count) as integer + 1] else undefined
            )
            idCache[id] = RexCas_MaterialIndex ex sub cache
        )
        idCache[id]
    )
    ex.MeshMaterials fm

    if sk != undefined do
    (
        max modify mode
        select obj
        modPanel.setCurrentObject sk
        local nsv = skinOps.GetNumberVertices sk
        if nsv != nv then append warnings (obj.name + ": the Skin modifier has " + nsv as string + " vertices but the mesh has " + nv as string + " (a modifier above Skin changes the topology); exported as rigid")
        else
        (
            local boneNode = for b = 1 to skinOps.GetNumberBones sk collect
            (
                local bn = skinOps.GetBoneName sk b 1
                local k = 0
                for i = 1 to nodes.count while k == 0 do if nodes[i] != undefined and nodes[i].name == bn do k = i
                if k == 0 do append warnings (obj.name + ": skin bone '" + bn + "' is not a node under the Scene Root, its weights are dropped")
                k - 1
            )
            local counts = #()
            local sn = #()
            local sw = #()
            for v = 1 to nsv do
            (
                local cnt = skinOps.GetVertexWeightCount sk v
                append counts cnt
                for j = 1 to cnt do
                (
                    append sn boneNode[skinOps.GetVertexWeightBoneID sk v j]
                    append sw (skinOps.GetVertexWeight sk v j)
                )
            )
            if sn.count == 0 do (append sn -1; append sw 0.0)
            ex.MeshSkin counts sn sw
        )
    )
    ex.MeshEnd()
    delete tm
    true
)

fn RexCas_Result info ex warnings =
(
    local s = info
    if ex.Warnings != "" do s += "\n\nWarnings:\n" + ex.Warnings
    if warnings.count > 0 do s += "\n" + RexCas_Join warnings "\n"
    s
)

-- Exports the scene as a CAS model. skinMode: #auto (per mesh: weighted when a vertex has 2+ bones, else flexi),
-- #flexi or #weighted (forced, for scripts).
-- lods: undefined, or #("80 50 10", minVerts, naming, rr): also writes reduced copies (see MaxExporter.SaveModelLods;
-- naming 0 = name_lod0..3, 1 = name_high / _med / _low / _lowest; rr: the Remaster's LOD rules).
-- autoSmooth: recompute smoothing groups by face angle (autoSmoothAngle, degrees) on the export snapshot only.
fn RexCas_DoExportModel fpath skinMode selectedOnly allFrames skipHidden lods:undefined autoSmooth:false autoSmoothAngle:45.0 =
(
    local ex = RexCas_New "MaxExporter"
    ex.ToolName = RexCas_ToolName
    ex.Author = RexCas_ExportAuthor()
    ex.Begin (RexCas_SceneAxis skipHidden:skipHidden) RexCas_Scale (1.0 / frameRate)
    RexCas_Progress 0 msg:"Nodes"
    local root = RexCas_FindRoot skipHidden:skipHidden
    local nodes = RexCas_CollectNodes root skipHidden:skipHidden
    RexCas_AddNodes ex nodes
    local t0 = animationRange.start.frame as integer
    local t1 = if allFrames then animationRange.end.frame as integer else t0
    for t = t0 to t1 do
    (
        RexCas_ProgressStep 5 25 (t - t0 + 1) (t1 - t0 + 1) msg:("Frame " + t as string)
        RexCas_AddFrame ex nodes t
    )
    local src = if selectedOnly then (selection as array) else (objects as array)
    local objs = for o in src where RexCas_IsMeshObj o and RexCas_Exportable o skipHidden collect o
    -- imported meshes keep their file order, new ones follow in scene order
    local keyed = for i = 1 to objs.count collect
    (
        local v = RexCas_GetProp objs[i] "cas_mesh_index"
        #((if v == undefined then 1000000 else v as integer), i, objs[i])
    )
    qsort keyed RexCas_CmpTwo
    objs = for k in keyed collect k[3]
    local cache = #(#(), #())
    local warnings = #()
    local oldSel = selection as array
    local tms = #()
    local keep = #()
    for i = 1 to objs.count do
    (
        local o = objs[i]
        RexCas_ProgressStep 25 35 i objs.count msg:("Mesh: " + o.name)
        local tm = at time t0 (snapshotAsMesh o)
        if tm.numverts == 0 or tm.numfaces == 0 then (append warnings (o.name + ": no faces, skipped"); delete tm)
        else
        (
            if autoSmooth do RexCas_AutoSmooth tm autoSmoothAngle
            append tms tm; append keep o
        )
    )
    local nrms = RexCas_GetNormals tms p0:35 p1:60
    for i = 1 to keep.count do
    (
        RexCas_ProgressStep 60 92 i keep.count msg:("Mesh: " + keep[i].name)
        RexCas_SendMesh ex keep[i] tms[i] nrms[i] nodes skinMode cache warnings skipHidden:skipHidden
    )
    max create mode
    if oldSel.count > 0 then select oldSel else clearSelection()
    RexCas_Progress 92 msg:(if lods == undefined then "Writing file" else "Building LODs")
    if lods != undefined then
        RexCas_Result ("Exported LODs:\n" + ex.SaveModelLods fpath allFrames lods[1] lods[2] (if lods.count > 2 then lods[3] else 0) (lods.count > 3 and lods[4] == true)) ex warnings
    else
        RexCas_Result ("Exported " + (filenameFromPath fpath) + ": " + ex.SaveModel fpath allFrames) ex warnings
)

-- Packed (unit) or scene CAS animation for this scene: the format of the last animation / model imported into it
-- (stored on the root), else packed for units (skinned meshes, v1 skeletons) and scene CAS for everything else.
fn RexCas_ScenePacked skipHidden:false =
(
    local root = RexCas_FindRoot skipHidden:skipHidden
    local f = if root == undefined then undefined else RexCas_GetProp root "cas_anim_format"
    if f == "packed" then true
    else if f == "scene" then false
    else
    (
        local skinned = false
        for o in geometry while not skinned do
            if RexCas_Exportable o skipHidden and o.modifiers[#Skin] != undefined do skinned = true
        if not skinned do for n in (RexCas_CollectNodes root skipHidden:skipHidden) where n != undefined and not skinned do
            if RexCas_GetProp n "InitialPosition" != undefined do skinned = true
        skinned
    )
)

-- Exports the animation of the scene nodes over frames t0..t1 (one key per Max frame).
fn RexCas_DoExportAnim fpath packed t0 t1 noTrans skipHidden:true =
(
    local ex = RexCas_New "MaxExporter"
    ex.ToolName = RexCas_ToolName
    ex.Author = RexCas_ExportAuthor()
    ex.Begin (RexCas_SceneAxis skipHidden:skipHidden) RexCas_Scale (1.0 / frameRate)
    local root = RexCas_FindRoot skipHidden:skipHidden
    local nodes = RexCas_CollectNodes root skipHidden:skipHidden
    if nodes.count < 2 do throw "There are no nodes to animate: link helpers / bones under the \"Scene Root\" or \"Armature\"."
    if t1 < t0 do throw "The end frame is before the start frame."
    RexCas_AddNodes ex nodes noTrans:noTrans
    for t = t0 to t1 do
    (
        RexCas_ProgressStep 0 95 (t - t0 + 1) (t1 - t0 + 1) msg:("Frame " + t as string)
        RexCas_AddFrame ex nodes t
    )
    RexCas_Progress 95 msg:"Writing file"
    RexCas_Result ("Exported " + (filenameFromPath fpath) + " (frames " + t0 as string + "-" + t1 as string + "), " + (if packed then "unit " else "engine / scene CAS: ") + ex.SaveAnim fpath packed) ex #()
)

-- Exports one animation per entry #(first frame, last frame, name) into dir (ending in a backslash): dir + name + ".cas".
-- xml: the path of a sequence .xml to write after the files (SequenceXml of the library), undefined for none.
fn RexCas_DoExportAnimSequence dir entries packed noTrans skipHidden xml:undefined =
(
    local n = entries.count
    local res = ""
    local problems = ""
    local xmlRows = ""
    for k = 1 to n do
    (
        local ent = entries[k]
        local f = dir + ent[3] + ".cas"
        RexCas_ProgressPart (100.0 * (k - 1) / n) (100.0 * k / n) ("File " + k as string + " / " + n as string + ": ")
        local r = undefined
        local err = undefined
        try (r = RexCas_DoExportAnim f packed ent[1] ent[2] noTrans skipHidden:skipHidden) catch (err = (getCurrentException()) as string)
        if err != undefined do
        (
            if matchPattern err pattern:"-- Runtime error: *" do err = substring err 19 -1
            local done = if k == 1 then "nothing was exported" else (k - 1) as string + " of the " + n as string + " files were exported"
            throw ("Sequence export stopped at " + (filenameFromPath f) + " (" + done + "):\n" + err)
        )
        local p = findString r "\n\n"
        res += "\n  " + k as string + ". " + (if p == undefined then r else substring r 1 (p - 1))
        if p != undefined do problems += "\n\n" + (filenameFromPath f) + ":" + substring r (p + 1) -1
        -- the frames the file holds: a packed file with an even number of frames lost its last one
        local last = ent[2]
        if packed and last > ent[1] and (mod (last - ent[1] + 1) 2) == 0 do last -= 1
        xmlRows += f + "\t" + ent[1] as string + "\t" + last as string + "\n"
    )
    RexCas_ProgressPart 0.0 100.0 ""
    local xmlNote = ""
    if xml != undefined do
    (
        local xmlErr = undefined
        try ((RexCas_New "SequenceXml").Write xml xmlRows) catch (xmlErr = (getCurrentException()) as string)
        if xmlErr != undefined do
            throw ("The " + n as string + " animations were exported, but the sequence file " + xml + " could not be written:\n" + xmlErr)
        xmlNote = "\n  Sequence file: " + (filenameFromPath xml)
    )
    "Exported a sequence of " + n as string + " animations to " + dir + ":" + res + xmlNote + problems
)

-- Shows the skeleton as linked bones after an import: Display Links on every bone below the root, so Max draws
-- each bone's links to its child bones. The root ("Scene Root" / "Armature") is not a bone and draws none.
-- Display only. Helpers with Bone On (set by the v2.06 test builds) get it turned off again; it made no links
-- show and could stretch their parents.
fn RexCas_ShowLinks =
(
    local root = RexCas_FindRoot()
    if root == undefined do return ok
    local nodes = RexCas_CollectNodes root
    root.showLinks = false
    for i = 2 to nodes.count where isValidNode nodes[i] do
    (
        local b = nodes[i]
        b.showLinksOnly = false
        b.showLinks = b.parent != undefined
        if isKindOf b Helper and b.boneEnable do b.setBoneEnable false 0
    )
    ok
)

-- Public entry points. The work runs with scene redraw off (modifier panel switches, Edit_Normals and skinning
-- would otherwise redraw the viewports at every stage); the scene is redrawn once when done, also on errors.
fn RexCas_ImportModel fpath importAnim:false keepNormals:true =
(
    local s
    try (s = with redraw off (RexCas_DoImportModel fpath importAnim keepNormals)) catch (completeRedraw(); throw())
    try (RexCas_ShowLinks()) catch ()
    completeRedraw()
    s
)

fn RexCas_ImportAnim fpath startF:0 place:#replace syncPos:false tcb:false =
(
    local s
    try (s = with redraw off (RexCas_DoImportAnim fpath startF place syncPos tcb)) catch (completeRedraw(); throw())
    try (RexCas_ShowLinks()) catch ()
    completeRedraw()
    RexCas_ExpSeqLast = undefined
    s
)

-- files: the .cas animations in the order they are played (see RexCas_DoImportAnimSequence).
fn RexCas_ImportAnimSequence files startF:0 place:#replace syncPos:true tcb:false =
(
    local s
    try (s = with redraw off (RexCas_DoImportAnimSequence files startF place syncPos tcb))
    catch (RexCas_ProgressPart 0.0 100.0 ""; completeRedraw(); throw())
    try (RexCas_ShowLinks()) catch ()
    completeRedraw()
    s
)

-- The .cas files of a sequence .xml (written by "Export sequence"), in its order. Throws when the file lists none or
-- some of them are missing (a file not at its path is also looked for next to the xml).
fn RexCas_ReadSequenceXml xml =
(
    local rows = filterString ((RexCas_New "SequenceXml").Read xml) "\r\n"
    local files = for l in rows collect (filterString l "\t")[1]
    if files.count == 0 do throw ("The sequence file " + (filenameFromPath xml) + " lists no animations.")
    local missing = for f in files where not (doesFileExist f) collect f
    if missing.count > 0 do
    (
        local shown = ""
        for i = 1 to amin missing.count 10 do shown += "\n" + missing[i]
        if missing.count > 10 do shown += "\n... and " + (missing.count - 10) as string + " more"
        throw ("These animations of " + (filenameFromPath xml) + " were not found:" + shown)
    )
    files
)

-- Imports the animations of a sequence .xml back to back, as RexCas_ImportAnimSequence (the frames in the xml are
-- not used for placing: every file starts on the frame after the previous one ends). The export sequence dialog
-- then starts with these files and the name of the xml.
fn RexCas_ImportAnimSequenceXml xml startF:0 place:#replace syncPos:true tcb:false =
(
    local files = RexCas_ReadSequenceXml xml
    local s = RexCas_ImportAnimSequence files startF:startF place:place syncPos:syncPos tcb:tcb
    if RexCas_ExpSeqLast != undefined do RexCas_ExpSeqLast[5] = getFilenameFile xml
    "Sequence file " + (filenameFromPath xml) + ": " + s
)

fn RexCas_ExportModel fpath skinMode:#auto selectedOnly:false allFrames:false skipHidden:true lods:undefined autoSmooth:false autoSmoothAngle:45.0 =
(
    local s
    try (s = with redraw off (RexCas_DoExportModel fpath skinMode selectedOnly allFrames skipHidden lods:lods autoSmooth:autoSmooth autoSmoothAngle:autoSmoothAngle)) catch (completeRedraw(); throw())
    completeRedraw()
    s
)

-- packed: undefined = pick the format from the scene (RexCas_ScenePacked). t0 / t1: undefined = animation range.
fn RexCas_ExportAnim fpath packed:undefined t0:undefined t1:undefined noTrans:false skipHidden:true =
(
    if packed == undefined do packed = RexCas_ScenePacked skipHidden:skipHidden
    if t0 == undefined do t0 = animationRange.start.frame as integer
    if t1 == undefined do t1 = animationRange.end.frame as integer
    local s
    try (s = with redraw off (RexCas_DoExportAnim fpath packed t0 t1 noTrans skipHidden:skipHidden)) catch (completeRedraw(); throw())
    completeRedraw()
    s
)

-- entries: #(first frame, last frame, name) per file, written as dir\name.cas (see RexCas_DoExportAnimSequence).
-- packed: undefined = pick the format from the scene (RexCas_ScenePacked). xml: also write this sequence .xml.
fn RexCas_ExportAnimSequence dir entries packed:undefined noTrans:false skipHidden:true xml:undefined =
(
    if packed == undefined do packed = RexCas_ScenePacked skipHidden:skipHidden
    if dir != "" and dir[dir.count] != "\\" do dir += "\\"
    local s
    try (s = with redraw off (RexCas_DoExportAnimSequence dir entries packed noTrans skipHidden xml:xml))
    catch (RexCas_ProgressPart 0.0 100.0 ""; completeRedraw(); throw())
    completeRedraw()
    s
)

fn RexCas_Dump fpath verbose:false = (RexCas_New "MaxImporter").Dump fpath verbose

-- ---------------------------------------------------------------------------------------------------------
-- skeleton tools (base pose)
-- ---------------------------------------------------------------------------------------------------------
global RexCas_Grasped

fn RexCas_Conv =
(
    local c = RexCas_New "MaxExporter"
    c.Begin (RexCas_SceneAxis()) RexCas_Scale (1.0 / frameRate)
    c
)

fn RexCas_SceneBones =
(
    local nodes = RexCas_CollectNodes (RexCas_FindRoot())
    for i = 2 to nodes.count where nodes[i] != undefined collect nodes[i]
)

-- Remembers the base pose of every bone: its cas_base_pose (or v1 InitialPosition), else its offset from the
-- parent at the start of the animation range (load the model without animation first).
fn RexCas_Grasp =
(
    local bns = RexCas_SceneBones()
    if bns.count == 0 do throw "There are no bones in this scene."
    local conv = RexCas_Conv()
    RexCas_Grasped = for b in bns collect
    (
        local base = RexCas_BaseOf b conv
        if base == undefined do
        (
            local p = at time animationRange.start (in coordsys parent b.pos)
            base = conv.GameOffset p.x p.y p.z
        )
        #(b.name, base)
    )
    "Grasped the base pose of " + RexCas_Grasped.count as string + " bones."
)

-- Stores the grasped base pose on the bones of this scene (matched by name, else by order when the counts match).
fn RexCas_Release =
(
    if RexCas_Grasped == undefined or RexCas_Grasped.count == 0 do throw "Grasp a base pose first: load the model without animation and press Grasp."
    local bns = RexCas_SceneBones()
    if bns.count == 0 do throw "There are no bones in this scene."
    local names = for g in RexCas_Grasped collect g[1]
    local byName = 0
    for b in bns do if findItem names b.name > 0 do byName += 1
    local n = 0
    if byName > 0 then
    (
        for b in bns do (local k = findItem names b.name; if k > 0 do (RexCas_SetProp b "cas_base_pose" RexCas_Grasped[k][2]; n += 1))
    )
    else if bns.count == RexCas_Grasped.count then
    (
        for i = 1 to bns.count do RexCas_SetProp bns[i] "cas_base_pose" RexCas_Grasped[i][2]
        n = bns.count
    )
    else throw ("The grasped skeleton (" + RexCas_Grasped.count as string + " bones) does not match this scene (" + bns.count as string + " bones).")
    "Released the base pose onto " + n as string + " of " + bns.count as string + " bones."
)

-- Bones of the scene skeleton without a stored base pose (cas_base_pose, or the v1 script's InitialPosition).
fn RexCas_BonesWithoutBase =
(
    local bns = try (RexCas_SceneBones()) catch (#())
    if bns.count == 0 do return #()
    local conv = RexCas_Conv()
    for b in bns where RexCas_BaseOf b conv == undefined collect b
)

-- Asked before an animation import / export (action: "import" / "export") when bones have no stored base pose:
-- packed import then takes it from the scene, which is animated after the first import, so a later animation
-- comes in offset (the top bone too high); export writes that pose as the base pose. True: go on.
fn RexCas_ConfirmBasePose action =
(
    if RexCas_NoUI == true do return true
    local missing = RexCas_BonesWithoutBase()
    if missing.count == 0 do return true
    local total = (RexCas_SceneBones()).count
    local names = for i = 1 to (amin 5 missing.count) collect missing[i].name
    local list = RexCas_Join names ", "
    if missing.count > names.count do list += ", ..."
    local msg = missing.count as string + " of " + total as string + " bones have no stored base pose (cas_base_pose):\n" + list + "\n\n"
    msg += "Without it the base pose is read from the scene, which is wrong once the skeleton is animated: "
    msg += "an animation imported after another one comes in offset (the first bone too high), and export writes a wrong base pose.\n\n"
    msg += "Store it first with 'Grasp' and 'Release' (Skeleton group): load the model without animation, press Grasp, "
    msg += "then Release in this scene.\n\nContinue the " + action + " anyway?"
    queryBox msg title:(RexCas_ToolName + " - no base pose")
)

-- Moves bones back to their base pose position (rotation is kept).
fn RexCas_ResetBones bns =
(
    local conv = RexCas_Conv()
    local n = 0
    undo (RexCas_ToolName + " reset bones") on for b in bns do
    (
        local base = RexCas_BaseOf b conv
        local p = if base == undefined then undefined else RexCas_ParseVec3 (conv.MaxOffset base)
        if p != undefined do (in coordsys parent b.pos = p; n += 1)
    )
    n
)

-- ---------------------------------------------------------------------------------------------------------
-- animation tools
-- ---------------------------------------------------------------------------------------------------------
global RexCas_CopiedFrame

-- Copies the pose of every bone at the current frame (parent-relative, so it pastes into other scenes too).
fn RexCas_CopyFrame =
(
    local bns = RexCas_SceneBones()
    if bns.count == 0 do throw "There are no bones in this scene."
    RexCas_CopiedFrame = for b in bns collect
        #(b.name, (if b.parent == undefined then b.transform else b.transform * inverse b.parent.transform))
    "Copied frame " + (currentTime.frame as integer) as string + " (" + bns.count as string + " bones)."
)

-- Pastes the copied pose at the current frame. keyed: set keys (animate on); else the pose is set without keys.
fn RexCas_PasteFrame keyed =
(
    if RexCas_CopiedFrame == undefined do throw "Copy a frame first."
    local bns = RexCas_SceneBones()
    local names = for c in RexCas_CopiedFrame collect c[1]
    local useNames = false
    for b in bns while not useNames do if findItem names b.name > 0 do useNames = true
    local n = 0
    undo (RexCas_ToolName + " paste frame") on with animate keyed for i = 1 to bns.count do
    (
        local b = bns[i]
        local k = if useNames then findItem names b.name else (if i <= names.count then i else 0)
        if k > 0 do
        (
            local m = RexCas_CopiedFrame[k][2]
            b.transform = if b.parent == undefined then m else m * b.parent.transform
            n += 1
        )
    )
    "Pasted " + n as string + " bones at frame " + (currentTime.frame as integer) as string + "."
)

-- Keys a bone on the world position and rotation of an object for every frame of the animation range.
fn RexCas_SyncBone b obj =
(
    local t0 = animationRange.start.frame as integer
    local t1 = animationRange.end.frame as integer
    undo (RexCas_ToolName + " sync bone") on
    (
        deleteKeys b #allKeys
        with animate on for t = t0 to t1 do at time t
        (
            local m = obj.transform
            b.transform = matrix3 (normalize m.row1) (normalize m.row2) (normalize m.row3) m.row4
        )
    )
    "Synced " + b.name + " to " + obj.name + " over frames " + t0 as string + "-" + t1 as string + "."
)

-- Links every bone straight to the root, keeping its world animation (animated buildings).
fn RexCas_FlattenBones =
(
    local root = RexCas_FindRoot()
    local bns = RexCas_SceneBones()
    if bns.count == 0 do throw "There are no bones in this scene."
    local t0 = animationRange.start.frame as integer
    local t1 = animationRange.end.frame as integer
    local saved = for t = t0 to t1 collect at time t (for b in bns collect b.transform)
    undo (RexCas_ToolName + " deparent bones") on
    (
        for b in bns do (b.parent = root; deleteKeys b #allKeys)
        with animate on for t = t0 to t1 do at time t
            for i = 1 to bns.count do bns[i].transform = saved[t - t0 + 1][i]
    )
    "Linked " + bns.count as string + " bones to the root, frames " + t0 as string + "-" + t1 as string + "."
)

-- ---------------------------------------------------------------------------------------------------------
-- UI
-- ---------------------------------------------------------------------------------------------------------
fn RexCas_Error = messageBox ((getCurrentException()) as string) title:RexCas_ToolName

try (destroyDialog RexCasProgress) catch ()

rollout RexCasProgress "RTW Cas Tools" width:320
(
    label lbl "" align:#left width:300
    progressbar pb value:0 color:(color 40 140 230) height:14
)

-- Closes the progress dialog and reports the result. quiet: success summaries go to the Listener, a message
-- box only appears for errors and problems the user must know about (results append those after a blank
-- line: exporter warnings such as dropped skin influences, missing nodes on import). Minor per-mesh notes
-- (e.g. no texture coordinates) follow on the next line and go to the Listener with the summary.
fn RexCas_Finish s err quiet:false =
(
    RexCas_ProgressEnd()
    RexCas_Busy = false
    -- import / export switch the command panel to Modify and Create, so bring the tool back
    try (if RexCasTools.open then setCommandPanelTaskMode #utility else openUtility RexCasTools) catch ()
    if err != undefined then messageBox err title:RexCas_ToolName
    else if s != undefined do
    (
        if quiet and findString s "\n\n" == undefined then format "%: %\n" RexCas_ToolName s
        else messageBox s title:RexCas_ToolName
    )
)

-- Save dialog for a .cas: the file name of the scene, in the folder of the last export of this kind (key "ModelDir" /
-- "AnimDir" in plugcfg\RexCas.ini; the scene folder the first time). overwritePrompt:false asks nothing when the
-- picked file exists (LOD export writes name_lodN / name_high.. files, not the picked name; RexCas_ConfirmLodFiles checks those).
-- Shown by a small helper process of the library (%TEMP%\RexCas), so Max's dark colours don't grey out its boxes.
fn RexCas_SaveDialog caption dirKey overwritePrompt:true =
(
    local ini = (getDir #plugcfg) + "\\RexCas.ini"
    local dir = getINISetting ini "Export" dirKey
    if dir == "" or not (doesDirectoryExist dir) do dir = maxFilePath
    local name = if maxFileName != "" then getFilenameFile maxFileName + ".cas" else ""
    local f = (RexCas_New "FileDialogs").Save caption "CAS files (*.cas)|*.cas" "cas" dir name overwritePrompt (windows.getMAXHWND())
    if f == "" then undefined else
    (
        setINISetting ini "Export" dirKey (getFilenamePath f)
        f
    )
)

-- Picks the files of an animation sequence (multi-select, in the folder of the last sequence or animation export),
-- then lets the user put them in order. Returns the paths in that order, or undefined when cancelled.
fn RexCas_PickAnimSequence =
(
    local ini = (getDir #plugcfg) + "\\RexCas.ini"
    local dir = getINISetting ini "Import" "AnimDir"
    if dir == "" or not (doesDirectoryExist dir) do dir = getINISetting ini "Export" "AnimDir"
    if dir == "" or not (doesDirectoryExist dir) do dir = maxFilePath
    local filter = "CAS files (*.cas)|*.cas|All files (*.*)|*.*"
    local hwnd = windows.getMAXHWND()
    local dlg = RexCas_New "FileDialogs"
    local picked = dlg.OpenMany "Import CAS animation sequence (select the files)" filter dir hwnd
    if picked == "" then undefined else
    (
        setINISetting ini "Import" "AnimDir" (getFilenamePath (filterString picked "\r\n")[1])
        local ordered = dlg.OrderFiles "Import animation sequence" filter picked hwnd
        local files = filterString ordered "\r\n"
        if files.count == 0 then undefined else files
    )
)

-- Picks the output folder of an animation sequence export (the open dialog look, in the folder of the last animation
-- export), then the files: name, first and last frame per row (RangesForm of the library). The rows of the last
-- sequence of this scene come back while its animation range is unchanged; a new list starts with one file over the
-- whole range, named after the scene. xml: also ask the name of the sequence .xml. Files that exist already are
-- listed for confirmation (No: back to the rows).
-- Returns #(folder, #(#(first, last, name), ...), xml path or undefined), or undefined when cancelled.
fn RexCas_PickAnimExportRanges packed:undefined skipHidden:true xml:false =
(
    local ini = (getDir #plugcfg) + "\\RexCas.ini"
    local dir = getINISetting ini "Export" "AnimDir"
    if dir == "" or not (doesDirectoryExist dir) do dir = maxFilePath
    local dlg = RexCas_New "FileDialogs"
    local hwnd = windows.getMAXHWND()
    -- the open dialog look (lists the .cas files already there); Max's folder browser when it can't be shown
    local folder = dlg.PickFolder "Export animation sequence: open the output folder, then press Open" "CAS files (*.cas)|*.cas|All files (*.*)|*.*" dir hwnd
    if folder == "*" do
    (
        local caption = "Export CAS animation sequence (select the output folder)"
        folder = if dir == "" then getSavePath caption:caption else getSavePath caption:caption initialDir:dir
    )
    if folder == "" do folder = undefined
    if folder == undefined then undefined else
    (
        if folder[folder.count] != "\\" do folder += "\\"
        setINISetting ini "Export" "AnimDir" folder
        if packed == undefined do packed = RexCas_ScenePacked skipHidden:skipHidden
        local t0 = animationRange.start.frame as integer
        local t1 = animationRange.end.frame as integer
        local scene = maxFilePath + maxFileName
        local chain = getINISetting ini "Export" "SequenceChain" != "0"
        local last = RexCas_ExpSeqLast
        -- (rows kept from an unsaved scene still apply once it is saved)
        local same = last != undefined and (last[1] == scene or last[1] == "") and last[2] == t0 and last[3] == t1
        local rows = if same then last[4]
            else t0 as string + "\t" + t1 as string + "\t" + (if maxFileName != "" then getFilenameFile maxFileName else "animation")
        local xmlName = if same and last.count >= 5 and last[5] != undefined then last[5] else ""
        local result = undefined
        local done = false
        while not done do
        (
            local res = dlg.ExportRanges "Export animation sequence" folder t0 t1 chain packed xml xmlName rows hwnd
            if res == "" then done = true else
            (
                local lines = filterString res "\r\n"
                local head = filterString lines[1] "\t"
                chain = head[1] == "1"
                xmlName = if xml and head.count > 1 then head[2] else ""
                setINISetting ini "Export" "SequenceChain" (if chain then "1" else "0")
                local entries = #()
                rows = ""
                for i = 2 to lines.count do
                (
                    local p = filterString lines[i] "\t"
                    append entries #(p[1] as integer, p[2] as integer, p[3])
                    rows += lines[i] + "\n"
                )
                RexCas_ExpSeqLast = #(scene, t0, t1, rows, (if xmlName != "" then xmlName else undefined))
                local existing = for ent in entries where doesFileExist (folder + ent[3] + ".cas") collect ent[3] + ".cas"
                if xmlName != "" and doesFileExist (folder + xmlName + ".xml") do append existing (xmlName + ".xml")
                local shown = ""
                for i = 1 to amin existing.count 10 do shown += "\n" + existing[i]
                if existing.count > 10 do shown += "\n... and " + (existing.count - 10) as string + " more"
                if existing.count == 0 or queryBox ("These files already exist in " + folder + ":" + shown + "\n\nReplace them?") title:RexCas_ToolName do
                (
                    result = #(folder, entries, (if xmlName != "" then folder + xmlName + ".xml" else undefined))
                    done = true
                )
            )
        )
        result
    )
)

-- The files a LOD export of f writes (LOD0 plus one per LOD above 0 pct, named as MaxExporter.SaveModelLods does;
-- naming 0 = name_lod0.., 1 = name_high..): true when none of them exists or the user agrees to replace them.
fn RexCas_ConfirmLodFiles f pcts naming =
(
    local n = 0
    for p in pcts where p > 0 do n += 1
    local names = filterString ((RexCas_New "MaxExporter").LodFileNames f n naming) "\n"
    local existing = ""
    for name in names where doesFileExist (getFilenamePath f + name) do existing += "\n" + name
    existing == "" or queryBox ("These files already exist:" + existing + "\n\nReplace them?") title:RexCas_ToolName
)

-- Scene callbacks of the open Export section: its frame spinners follow the animation range of the scene.
fn RexCas_AutoSyncRange =
    if RexCas_NoUI != true and classOf RexCasRoExport == RolloutClass and (try (RexCasRoExport.open) catch (false)) do
        try (RexCasRoExport.syncRange()) catch ()

fn RexCas_RangeCallbacks enable =
(
    callbacks.removeScripts id:#RexCasRange
    if enable do
        for ev in #(#animationRangeChange, #timeunitsChange, #filePostOpen, #systemPostNew, #systemPostReset) do
            callbacks.addScript ev "RexCas_AutoSyncRange()" id:#RexCasRange
)

-- Reloading: the old utility must be closed before it is redefined (redefining an open rollout crashes Max, and one
-- left behind shows up next to the new one). While another command panel shows, .open is false, yet Max puts the
-- utility back when the Utilities panel returns; closeUtility only works reliably with the Utilities panel showing.
-- So close it regardless, before and after switching to the Utilities panel (its close handler removes the sections).
-- Sections still showing after that (left behind without their utility, e.g. by an earlier load that failed half-way)
-- are removed from the Utilities panel themselves. Stop the reload with a message rather than crash when the old
-- utility or a section still won't close.
if RexCas_NoUI != true and classOf RexCasTools == RolloutClass do
(
    local sections = #(RexCasRoSettings, RexCasRoSkeleton, RexCasRoFlags, RexCasRoImport, RexCasRoExport, RexCasRoAnims, RexCasRoDebug)
    try (closeUtility RexCasTools) catch ()
    try (setCommandPanelTaskMode #utility) catch ()
    try (windows.processPostedMessages()) catch ()
    try (closeUtility RexCasTools) catch ()
    for ro in sections where classOf ro == RolloutClass and (try (ro.open) catch (false)) do try (removeRollout ro) catch ()
    if (try (RexCasTools.open) catch (false)) do
    (
        try (closeUtility RexCasTools) catch ()
        try (removeRollout RexCasTools) catch ()
    )
    local still = ""
    for ro in (#(RexCasTools) + sections) where classOf ro == RolloutClass and (try (ro.open) catch (false)) do
        still += (if still == "" then "" else ", ") + (try (ro.name as string) catch ("?"))
    if still != "" do
        throw (RexCas_ToolName + " could not close its open panel to reload (still open: " + still + "). Close the " + RexCas_ToolName + " utility (Utilities panel, or restart Max) and run the script again.")
)

global RexCas_PickNames
global RexCas_PickResult
try (destroyDialog RexCasPickBone) catch ()

rollout RexCasPickBone "Select a bone from the list" width:200
(
    label lbl1 "Select the bone you want to sync to"
    label lbl2 ""
    dropdownlist ddBone "" align:#center width:160
    button btnOk "Continue" width:130 height:30
    on RexCasPickBone open do (ddBone.items = RexCas_PickNames; lbl2.text = "(" + (if selection.count == 1 then selection[1].name else "") + ")")
    on btnOk pressed do (RexCas_PickResult = ddBone.selection; destroyDialog RexCasPickBone)
)

-- Panel state kept while Max runs (script reloads, the tool closing when import switches the command panel):
-- RexCas_UIState holds the options by number, RexCas_Sections which sections are expanded (all collapsed at first).
fn RexCas_UIGet i def =
(
    local st = RexCas_UIState
    if st != undefined and st.count >= i and st[i] != undefined and classOf st[i] == classOf def then st[i] else def
)
fn RexCas_UISet i v = (if RexCas_UIState == undefined do RexCas_UIState = #(); RexCas_UIState[i] = v)
fn RexCas_SectionOpen i = RexCas_Sections != undefined and RexCas_Sections.count >= i and RexCas_Sections[i] == true
fn RexCas_SetSection i st = (if RexCas_Sections == undefined do RexCas_Sections = #(); RexCas_Sections[i] = st)

-- small tools: the message box only appears for errors, results go to the Listener
fn RexCas_Report s = if s != undefined do format "%: %\n" RexCas_ToolName s

-- The sections of the tool: one rollout each, added under the utility rolled up (see RexCas_Rollouts).
rollout RexCasRoSettings "Settings"
(
    label lblAxis "Axis mapping (root):" width:130
    dropdownlist ddAxis "" items:#("Scene Root (RTW)", "Armature (Collada)") selection:(RexCas_Axis + 1) width:130 align:#center tooltip:"Used when importing a model. Export and animation import follow the root in the scene: 'Armature' = Collada, 'Scene Root' = RTW."
    spinner spScale "Units / m:" range:[0.001, 100000, RexCas_Scale] type:#float width:75 align:#center tooltip:"Max units per game metre. CAS files store metres: 1 = 1 Max unit per metre (a soldier is about 1.8 units tall), 100 = centimetres. Import multiplies by it, export divides by it, so use the same value both ways."

    on RexCasRoSettings open do
    (
        if RexCas_FindRoot() != undefined do RexCas_Axis = RexCas_SceneAxis()
        ddAxis.selection = RexCas_Axis + 1
        spScale.value = RexCas_Scale
    )
    on RexCasRoSettings rolledUp st do RexCas_SetSection 1 st
    on ddAxis selected i do (RexCas_Axis = i - 1; RexCas_AxisChosen = true)
    on spScale changed v do RexCas_Scale = v
)

rollout RexCasRoSkeleton "Skeleton"
(
    label clingLabel1 "Click on the 'Grasp' button"
    label clingLabel2 "to copy current model's"
    label clingLabel3 "bone positions into memory"
    groupBox clingLine1 width:130 height:2
    button btnGrasp "Grasp" width:100 tooltip:"Remember the base pose of the skeleton (load the model without animation first). You can then switch to another scene."
    button btnRelease "Release" width:100 tooltip:"Store the grasped base pose on the bones of this scene (by name, else by order). Animation import and export use it."
    groupBox clingLine2 width:130 height:2
    button btnResetBone "Reset Bone" width:100 tooltip:"Move the selected bones back to their base pose position at the current frame."
    button btnResetAll "Reset All" width:100 tooltip:"Move every bone back to its base pose position at the current frame."

    on RexCasRoSkeleton rolledUp st do RexCas_SetSection 2 st
    on btnGrasp pressed do if not RexCas_Busy do try (RexCas_Report (RexCas_Grasp())) catch (RexCas_Error())
    on btnRelease pressed do if not RexCas_Busy do try (RexCas_Report (RexCas_Release())) catch (RexCas_Error())
    on btnResetBone pressed do if not RexCas_Busy do
        try (RexCas_Report ("Reset " + (RexCas_ResetBones (selection as array)) as string + " bones to the base pose.")) catch (RexCas_Error())
    on btnResetAll pressed do if not RexCas_Busy do
        try (RexCas_Report ("Reset " + (RexCas_ResetBones (RexCas_SceneBones())) as string + " bones to the base pose.")) catch (RexCas_Error())
)

rollout RexCasRoFlags "Bone Flags"
(
    label bsclingLabel1 "Functions below only"
    label bsclingLabel2 "work on currently"
    label bsclingLabel3 "selected bones"
    button btnForce "Force Transform" width:100 tooltip:"For animation export: always write translation keys for the selected bones."
    button btnSkip "Skip Transform" width:100 tooltip:"For animation export: never write translation keys for the selected bones."
    button btnAuto "Reset" width:100 tooltip:"Remove the export flag: translation keys are only written when the bone moves."

    fn setFlag force skip =
    (
        for o in selection do
        (
            RexCas_SetProp o "ForcePosition" (if force then "true" else undefined)
            RexCas_SetProp o "SkipPosition" (if skip then "true" else undefined)
        )
    )

    on RexCasRoFlags rolledUp st do RexCas_SetSection 3 st
    on btnForce pressed do setFlag true false
    on btnSkip pressed do setFlag false true
    on btnAuto pressed do setFlag false false
)

rollout RexCasRoImport "Import"
(
    label lblImpModel " === MESHES ===" height:15 align:#center
    checkbox cbModelAnim "Import anim keys" width:130 height:15 checked:false tooltip:"Also import the keys stored in the model file (unit models carry a stand animation). Sets the scene to 20 FPS, the game's animation rate."
    button btnImportModel "Import CAS" width:130 height:30 tooltip:"Import a .CAS model (rigid and skinned meshes, skeleton)."
    label lblImpAnim " === ANIMATIONS ===" height:15 align:#center
    radiobuttons rbRot labels:#("Euler XYZ", "TCB Rotation") width:140 height:30 tooltip:"Rotation controller of the bones when the animation replaces the existing keys. Euler XYZ is the most useful in the Curve Editor."
    dropdownlist ddPlace "" items:#("Replace keys", "Insert at start", "Append at end") width:130 align:#center tooltip:"Replace: delete the keys and start at 'At frame'. Insert: shift the existing keys and put the animation in front. Append: add it after the last key."
    spinner spStart "At frame:" type:#integer range:[-100000, 100000, 0] width:75 align:#center scale:1 tooltip:"Replace: the frame the animation starts at."
    checkbox cbSyncPos "Sync Pos" width:130 height:15 enabled:false tooltip:"Insert / append (and between the files of a sequence): move the skeleton horizontally so the joined animations do not jump."
    checkbox cbAnimSeq "Import sequence" width:130 height:15 tooltip:"Pick several .CAS animations, put them in order and import them back to back: each one starts on the frame after the previous one ends. Sync Pos also joins the files to each other."
    checkbox cbImpXml "From .xml file" width:120 height:15 offset:[10, 0] enabled:false tooltip:"Import sequence: pick a sequence .xml (written by 'Export sequence') and import its animations in its order, without the sequence dialog. A file that moved is also looked for next to the xml."
    button btnImportAnim "Import Animation" width:130 height:30 offset:[0, 5] tooltip:"Import a .CAS animation. Scene CAS animations are matched by node name; packed (game) animations are applied to the scene skeleton. Sets the scene to 20 FPS, the rate the game plays animations at."

    fn updatePlace =
    (
        spStart.enabled = ddPlace.selection == 1
        cbSyncPos.enabled = ddPlace.selection != 1 or cbAnimSeq.checked
        cbImpXml.enabled = cbAnimSeq.checked
    )

    on RexCasRoImport open do
    (
        cbModelAnim.checked = RexCas_UIGet 1 cbModelAnim.checked
        spStart.value = RexCas_UIGet 6 spStart.value
        rbRot.state = RexCas_UIGet 7 rbRot.state
        ddPlace.selection = RexCas_UIGet 8 ddPlace.selection
        cbSyncPos.checked = RexCas_UIGet 9 cbSyncPos.checked
        cbAnimSeq.checked = RexCas_UIGet 19 cbAnimSeq.checked
        cbImpXml.checked = RexCas_UIGet 21 cbImpXml.checked
        updatePlace()
    )
    on RexCasRoImport close do
    (
        RexCas_UISet 1 cbModelAnim.checked; RexCas_UISet 6 spStart.value; RexCas_UISet 7 rbRot.state
        RexCas_UISet 8 ddPlace.selection; RexCas_UISet 9 cbSyncPos.checked; RexCas_UISet 19 cbAnimSeq.checked
        RexCas_UISet 21 cbImpXml.checked
    )
    on RexCasRoImport rolledUp st do RexCas_SetSection 4 st
    on ddPlace selected i do updatePlace()
    on cbAnimSeq changed v do updatePlace()

    -- every handler reads its options before starting: the panel may change while the job runs
    on btnImportModel pressed do if not RexCas_Busy do
    (
        local f = getOpenFileName caption:"Import CAS model" types:"CAS files (*.cas)|*.cas|All files (*.*)|*.*|"
        if f != undefined do
        (
            local anim = cbModelAnim.checked
            local s = undefined
            local err = undefined
            RexCas_Busy = true
            RexCas_ProgressBegin ("Importing " + filenameFromPath f)
            try (s = RexCas_ImportModel f importAnim:anim) catch (err = (getCurrentException()) as string)
            RexCas_Finish s err quiet:true
        )
    )
    on btnImportAnim pressed do if not RexCas_Busy and RexCas_ConfirmBasePose "import" do
    (
        local st = spStart.value
        local place = #(#replace, #insert, #append)[ddPlace.selection]
        local sync = cbSyncPos.checked
        local tcb = rbRot.state == 2
        local s = undefined
        local err = undefined
        if cbAnimSeq.checked and cbImpXml.checked then
        (
            local ini = (getDir #plugcfg) + "\\RexCas.ini"
            local dir = getINISetting ini "Import" "AnimDir"
            if dir == "" or not (doesDirectoryExist dir) do dir = getINISetting ini "Export" "AnimDir"
            if dir != "" and dir[dir.count] != "\\" do dir += "\\"
            local types = "Sequence files (*.xml)|*.xml|All files (*.*)|*.*|"
            local xml = if dir != "" and doesDirectoryExist dir then getOpenFileName caption:"Import CAS animation sequence (.xml)" filename:dir types:types
                else getOpenFileName caption:"Import CAS animation sequence (.xml)" types:types
            if xml != undefined do
            (
                setINISetting ini "Import" "AnimDir" (getFilenamePath xml)
                RexCas_Busy = true
                RexCas_ProgressBegin ("Importing the sequence " + filenameFromPath xml)
                try (s = RexCas_ImportAnimSequenceXml xml startF:st place:place syncPos:sync tcb:tcb) catch (err = (getCurrentException()) as string)
                RexCas_Finish s err quiet:true
            )
        )
        else if cbAnimSeq.checked then
        (
            local files = undefined
            try (files = RexCas_PickAnimSequence()) catch (err = (getCurrentException()) as string)
            if files != undefined do
            (
                RexCas_Busy = true
                RexCas_ProgressBegin ("Importing a sequence of " + files.count as string + " animations")
                try (s = RexCas_ImportAnimSequence files startF:st place:place syncPos:sync tcb:tcb) catch (err = (getCurrentException()) as string)
            )
            if files != undefined or err != undefined do RexCas_Finish s err quiet:true
        )
        else
        (
            local f = getOpenFileName caption:"Import CAS animation" types:"CAS files (*.cas)|*.cas|All files (*.*)|*.*|"
            if f != undefined do
            (
                RexCas_Busy = true
                RexCas_ProgressBegin ("Importing " + filenameFromPath f)
                try (s = RexCas_ImportAnim f startF:st place:place syncPos:sync tcb:tcb) catch (err = (getCurrentException()) as string)
                RexCas_Finish s err quiet:true
            )
        )
    )
)

rollout RexCasRoExport "Export"
(
    checkbox cbAuthor "Author:" width:70 height:15 checked:RexCas_AuthorOn across:2 tooltip:"Write an AUTHOR line with the picked name into the info block of every exported model and animation. Kept between Max sessions."
    button btnAuthors "Edit..." width:50 height:18 align:#right offset:[0, -1] tooltip:"Add, remove, rename or reorder the author names of the list. Kept between Max sessions."
    dropdownlist ddAuthor "" items:RexCas_Authors width:130 align:#center enabled:RexCas_AuthorOn tooltip:"The name written as AUTHOR into exported files."
    label lblExpModel " === MESHES ===" height:15 align:#center
    checkbox cbSelOnly "Selected meshes only" width:130 height:15
    checkbox cbSkipHidden "Ignore Hidden / Frozen" width:130 height:15 checked:true tooltip:"Applies to model and animation export: skip hidden / frozen meshes, bones and armatures, including their descendants. Turn off to export them too."
    checkbox cbAutoSmooth "Auto Smooth" width:130 height:15 tooltip:"Recompute smoothing groups by face angle before export, like the old Smooth modifier's Auto Smooth button. Only applied to the temporary export copy: the scene mesh itself is never touched."
    spinner spSmoothAngle "Angle:" type:#float range:[0.0, 180.0, 45.0] width:75 align:#center enabled:false tooltip:"Faces within this angle of each other (in degrees) are smoothed together; a bigger angle smooths over sharper edges."
    checkbox cbAnimModel "Animated (all frames)" width:130 height:15 tooltip:"Write every frame of the animation range (animated buildings / engines). Off: the first frame is the bind pose."
    checkbox cbLods "Export LODs" width:130 height:15 tooltip:"Also write reduced copies of the model next to it: name_lod0.cas (full) and name_lod1..3.cas, or name_high / _med / _low / _lowest.cas (see the names below). The scene is not changed: the meshes are reduced while exporting, keeping uv seams, hard edges, material borders, open edges and skin weights."
    dropdownlist ddLodNames "" items:#("Names: lod0..lod3 (RR)", "Names: high..lowest (OG)") width:130 align:#center enabled:false tooltip:"File names of the LODs. RR: name_lod0.cas (full), name_lod1, _lod2, _lod3. OG (original RTW): name_high.cas (full), name_med, _low, _lowest. A LOD suffix on the picked file name is replaced. Kept between Max sessions."
    checkbox cbLodRR "RR rules" width:130 height:15 enabled:false tooltip:"Follow the Remaster's LOD rules: skinned meshes are weighted (model_flexi_m, up to 2 bones per vertex) in LOD0, which RR needs or it crashes, and flexi (1 bone per vertex) in LOD1..3. Warns when a skinned model has more than 32751 vertices in a file, or a mesh of a static model has (counted as in the file: split by uv / normal). Kept between Max sessions."
    spinner spLod1 "LOD1 pct:" type:#integer range:[0, 99, 80] width:75 align:#center enabled:false tooltip:"Vertices kept in LOD1, in percent of LOD0. 0 = no LOD1."
    spinner spLod2 "LOD2 pct:" type:#integer range:[0, 99, 50] width:75 align:#center enabled:false tooltip:"Vertices kept in LOD2, in percent of LOD0. 0 = no LOD2."
    spinner spLod3 "LOD3 pct:" type:#integer range:[0, 99, 10] width:75 align:#center enabled:false tooltip:"Vertices kept in LOD3, in percent of LOD0. 0 = no LOD3."
    spinner spLodMin "Min. verts:" type:#integer range:[0, 100000, 50] width:75 align:#center enabled:false tooltip:"No mesh is reduced below this many vertices; smaller meshes are kept as they are."
    button btnExportModel "Export CAS" width:130 height:30 tooltip:"Export the scene as a .CAS model."
    label lblExpAnim " === ANIMATIONS ===" height:15 align:#center
    spinner spExpStart "Start Frame:" type:#integer range:[-100000, 100000, 0] width:75 align:#center scale:1 tooltip:"First frame of the animation to export."
    spinner spExpEnd "End Frame:" type:#integer range:[-100000, 100000, 100] width:75 align:#center scale:1 tooltip:"Last frame of the animation to export."
    button btnSyncRange "Sync" width:30 height:40 offset:[57, -43] tooltip:"Sync the spinners with the animation range of the scene. Done automatically when the range changes or another scene is opened."
    dropdownlist ddAnimFmt "" items:#("Format: Auto", "Unit (packed)", "Engine (scene CAS)") width:130 align:#center tooltip:"Auto: unit (packed) for skinned units / v1 skeletons or after importing a packed animation, else engine. Unit: the bone-order format of soldiers and mounts (pack.dat). Engine: named nodes, loaded as a loose file (siege engines, animated buildings)."
    checkbox cbNoTrans "Force no translations" width:130 height:15 checked:false tooltip:"No translation keys for any bone below the top level (the top-level bone keeps moving the skeleton). Overrides the bone flags."
    checkbox cbExpSeq "Export sequence" width:130 height:15 tooltip:"Export several animations at once: pick the output folder, then give every file its name and first / last frame (+ adds a file, - removes one). 'Chain the frames' starts each file on the frame after the previous one ends."
    checkbox cbExpXml "Write sequence .xml" width:120 height:15 offset:[10, 0] enabled:false tooltip:"Export sequence: also write a sequence .xml next to the files (named in the sequence dialog), listing their full paths and first / last frames in order. 'Import sequence' + 'From .xml file' imports it again."
    button btnExportAnim "Export Animation" width:130 height:30 tooltip:"Export a .CAS animation in the chosen format, one key per Max frame. The game plays unit (packed) animations at 20 frames per second."

    fn updateLods =
    (
        local en = cbLods.checked
        spLod1.enabled = en; spLod2.enabled = en; spLod3.enabled = en; spLodMin.enabled = en; ddLodNames.enabled = en; cbLodRR.enabled = en
    )
    fn syncRange =
    (
        spExpStart.value = animationRange.start.frame as integer
        spExpEnd.value = animationRange.end.frame as integer
    )

    -- the author list after a change of the names: the picked name stays picked (else the first name)
    fn updateAuthors =
    (
        local i = findItem RexCas_Authors RexCas_Author
        if i == 0 and RexCas_Authors.count > 0 do i = 1
        RexCas_Author = if i > 0 then RexCas_Authors[i] else ""
        ddAuthor.items = RexCas_Authors
        ddAuthor.selection = i
        ddAuthor.enabled = cbAuthor.checked
        setINISetting RexCas_Ini "Export" "Author" RexCas_Author
    )
    fn editAuthors =
    (
        local names = ""
        for n in RexCas_Authors do names += n + "\n"
        local hint = "The names to pick as Author in the Export panel. The picked name is written as the AUTHOR line of every exported .cas file. Empty rows are left out."
        local res = try ((RexCas_New "FileDialogs").EditNames "Author names" hint names (windows.getMAXHWND())) catch (RexCas_Error(); "")
        if res != "" do
        (
            local old = findItem RexCas_Authors RexCas_Author
            local oldCount = RexCas_Authors.count
            local lines = filterString res "\r\n"
            RexCas_Authors = for i = 2 to lines.count collect lines[i]
            -- renamed: same number of names and the picked one gone, so the name on its row is picked
            if findItem RexCas_Authors RexCas_Author == 0 and old > 0 and RexCas_Authors.count == oldCount do RexCas_Author = RexCas_Authors[old]
            RexCas_SaveAuthors()
            updateAuthors()
        )
    )

    on RexCasRoExport open do
    (
        updateAuthors()
        cbSelOnly.checked = RexCas_UIGet 3 cbSelOnly.checked
        cbSkipHidden.checked = RexCas_UIGet 4 cbSkipHidden.checked
        cbAnimModel.checked = RexCas_UIGet 5 cbAnimModel.checked
        cbNoTrans.checked = RexCas_UIGet 10 cbNoTrans.checked
        ddAnimFmt.selection = RexCas_UIGet 13 ddAnimFmt.selection
        cbLods.checked = RexCas_UIGet 14 cbLods.checked
        spLod1.value = RexCas_UIGet 15 spLod1.value
        spLod2.value = RexCas_UIGet 16 spLod2.value
        spLod3.value = RexCas_UIGet 17 spLod3.value
        spLodMin.value = RexCas_UIGet 18 spLodMin.value
        ddLodNames.selection = if getINISetting RexCas_Ini "Export" "LodNames" == "1" then 2 else 1
        cbLodRR.checked = getINISetting RexCas_Ini "Export" "LodRR" == "1"
        cbExpSeq.checked = RexCas_UIGet 20 cbExpSeq.checked
        cbExpXml.checked = RexCas_UIGet 22 cbExpXml.checked
        cbAutoSmooth.checked = RexCas_UIGet 23 cbAutoSmooth.checked
        spSmoothAngle.value = RexCas_UIGet 24 spSmoothAngle.value
        spSmoothAngle.enabled = cbAutoSmooth.checked
        cbExpXml.enabled = cbExpSeq.checked
        updateLods()
        syncRange()
        RexCas_RangeCallbacks true
    )
    on RexCasRoExport close do
    (
        RexCas_RangeCallbacks false
        RexCas_UISet 3 cbSelOnly.checked; RexCas_UISet 4 cbSkipHidden.checked
        RexCas_UISet 5 cbAnimModel.checked; RexCas_UISet 10 cbNoTrans.checked; RexCas_UISet 13 ddAnimFmt.selection
        RexCas_UISet 14 cbLods.checked; RexCas_UISet 15 spLod1.value; RexCas_UISet 16 spLod2.value
        RexCas_UISet 17 spLod3.value; RexCas_UISet 18 spLodMin.value; RexCas_UISet 20 cbExpSeq.checked
        RexCas_UISet 22 cbExpXml.checked; RexCas_UISet 23 cbAutoSmooth.checked; RexCas_UISet 24 spSmoothAngle.value
    )
    on RexCasRoExport rolledUp st do RexCas_SetSection 5 st
    on cbExpSeq changed v do cbExpXml.enabled = v
    on cbLods changed v do updateLods()
    on ddLodNames selected i do setINISetting RexCas_Ini "Export" "LodNames" ((i - 1) as string)
    on cbLodRR changed v do setINISetting RexCas_Ini "Export" "LodRR" (if v then "1" else "0")
    on cbAutoSmooth changed v do spSmoothAngle.enabled = v
    on cbAuthor changed v do
    (
        ddAuthor.enabled = v
        RexCas_AuthorOn = v
        setINISetting RexCas_Ini "Export" "AuthorOn" (if v then "1" else "0")
        -- nothing to pick yet: ask the names first
        if v and RexCas_Authors.count == 0 do editAuthors()
    )
    on btnAuthors pressed do editAuthors()
    on ddAuthor selected i do
    (
        RexCas_Author = RexCas_Authors[i]
        setINISetting RexCas_Ini "Export" "Author" RexCas_Author
    )
    on btnSyncRange pressed do syncRange()

    -- every handler reads its options before starting: the panel may change while the job runs
    on btnExportModel pressed do if not RexCas_Busy do
    (
        local f = if cbLods.checked then RexCas_SaveDialog "Export CAS model LODs (base name)" "ModelDir" overwritePrompt:false else RexCas_SaveDialog "Export CAS model" "ModelDir"
        if f != undefined and cbLods.checked and not (RexCas_ConfirmLodFiles f #(spLod1.value, spLod2.value, spLod3.value) (ddLodNames.selection - 1)) do f = undefined
        if f != undefined do
        (
            local sel = cbSelOnly.checked
            local allF = cbAnimModel.checked
            local skip = cbSkipHidden.checked
            local autoSm = cbAutoSmooth.checked
            local autoSmAngle = spSmoothAngle.value
            local lods = if cbLods.checked then
                #(spLod1.value as string + " " + spLod2.value as string + " " + spLod3.value as string, spLodMin.value, ddLodNames.selection - 1, cbLodRR.checked)
                else undefined
            local s = undefined
            local err = undefined
            RexCas_Busy = true
            RexCas_ProgressBegin ("Exporting " + filenameFromPath f)
            try (s = RexCas_ExportModel f selectedOnly:sel allFrames:allF skipHidden:skip lods:lods autoSmooth:autoSm autoSmoothAngle:autoSmAngle) catch (err = (getCurrentException()) as string)
            RexCas_Finish s err quiet:true
        )
    )
    on btnExportAnim pressed do if not RexCas_Busy and RexCas_ConfirmBasePose "export" do
    (
        local noTrans = cbNoTrans.checked
        local skip = cbSkipHidden.checked
        local packed = #(undefined, true, false)[ddAnimFmt.selection]
        local s = undefined
        local err = undefined
        if cbExpSeq.checked then
        (
            local pick = undefined
            try (pick = RexCas_PickAnimExportRanges packed:packed skipHidden:skip xml:cbExpXml.checked) catch (err = (getCurrentException()) as string)
            if pick != undefined do
            (
                RexCas_Busy = true
                RexCas_ProgressBegin ("Exporting a sequence of " + pick[2].count as string + " animations")
                try (s = RexCas_ExportAnimSequence pick[1] pick[2] packed:packed noTrans:noTrans skipHidden:skip xml:pick[3]) catch (err = (getCurrentException()) as string)
            )
            if pick != undefined or err != undefined do RexCas_Finish s err quiet:true
        )
        else
        (
            local f = RexCas_SaveDialog "Export CAS animation" "AnimDir"
            if f != undefined do
            (
                local t0 = spExpStart.value
                local t1 = spExpEnd.value
                RexCas_Busy = true
                RexCas_ProgressBegin ("Exporting " + filenameFromPath f)
                try (s = RexCas_ExportAnim f packed:packed t0:t0 t1:t1 noTrans:noTrans skipHidden:skip) catch (err = (getCurrentException()) as string)
                RexCas_Finish s err quiet:true
            )
        )
    )
)

rollout RexCasRoAnims "Animations"
(
    checkbox cbCurFrame "Current frame only" width:130 height:15 checked:true tooltip:"On: paste the pose at the current frame without setting keys. Off: paste as keys (animate on)."
    button btnCopyFrame "Copy Frame" width:130 height:30 tooltip:"Copy the pose of every bone at the current frame into memory. Can be pasted into other scenes too."
    button btnPasteFrame "Paste Frame" width:130 height:30 tooltip:"Paste the copied pose at the current frame (matched by bone name, else by order)."
    button btnSyncBone "Sync Bone" width:130 height:30 tooltip:"Sync a bone to the selected object: every frame of the animation range is keyed on the object's world position and rotation."
    button btnDeparent "Deparent Bones" width:130 height:30 tooltip:"Link every bone straight to the root, keeping its world animation. Useful for animated buildings (no bone hierarchy there)."

    on RexCasRoAnims open do cbCurFrame.checked = RexCas_UIGet 11 cbCurFrame.checked
    on RexCasRoAnims close do RexCas_UISet 11 cbCurFrame.checked
    on RexCasRoAnims rolledUp st do RexCas_SetSection 6 st
    on btnCopyFrame pressed do if not RexCas_Busy do try (RexCas_Report (RexCas_CopyFrame())) catch (RexCas_Error())
    on btnPasteFrame pressed do if not RexCas_Busy do try (RexCas_Report (RexCas_PasteFrame (not cbCurFrame.checked))) catch (RexCas_Error())
    on btnSyncBone pressed do if not RexCas_Busy do
    (
        if selection.count != 1 then messageBox "Select the one object whose animation the bone should follow." title:RexCas_ToolName
        else
        (
            local obj = selection[1]
            local bns = for b in RexCas_SceneBones() where b != obj collect b
            if bns.count == 0 then messageBox "There are no bones in this scene." title:RexCas_ToolName
            else
            (
                RexCas_PickNames = for b in bns collect b.name
                RexCas_PickResult = undefined
                createDialog RexCasPickBone modal:true
                if RexCas_PickResult != undefined do
                    try (RexCas_Report (RexCas_SyncBone bns[RexCas_PickResult] obj)) catch (RexCas_Error())
            )
        )
    )
    on btnDeparent pressed do if not RexCas_Busy do
        if queryBox "Link every bone straight to the root, keeping its world animation over the animation range?" title:RexCas_ToolName do
            try (RexCas_Report (RexCas_FlattenBones())) catch (RexCas_Error())
)

rollout RexCasRoDebug "Debug"
(
    button btnDump "Dump CAS" width:130 height:30 tooltip:"Print the contents of a CAS file to the MAXScript Listener."

    on RexCasRoDebug rolledUp st do RexCas_SetSection 7 st
    on btnDump pressed do
    (
        local f = getOpenFileName caption:"Dump CAS" types:"CAS files (*.cas)|*.cas|All files (*.*)|*.*|"
        if f != undefined do try (format "%\n" (RexCas_Dump f); actionMan.executeAction 0 "40472") catch (RexCas_Error())
    )
)

-- the sections in panel order; their number is the one passed to RexCas_SetSection
fn RexCas_Rollouts = #(RexCasRoSettings, RexCasRoSkeleton, RexCasRoFlags, RexCasRoImport, RexCasRoExport, RexCasRoAnims, RexCasRoDebug)

-- The tool: the info header, with the sections added under it while it is open. A section starts collapsed and keeps
-- the state the user gives it while Max runs.
utility RexCasTools "RTW Cas Tools"
(
    group "Info:"
    (
        label titleLabel1 "RTWCas"
        label titleLabel2 "v" forecolor:(color 0 20 80)
        label empt " "
        label titleLabel3 "Use this tool to import" color:(color 0 180 50)
        label titleLabel4 "or export .CAS files." color:(color 0 180 50)
        hyperlink author "by Sirrianus Dagovax" align:#center address:"mailto:dagovax@gmail.com" color:(color 0 0 170) hoverColor:(color 170 0 0)
    )

    on RexCasTools open do
    (
        RexCasTools.title = RexCas_ToolName
        titleLabel2.text = "v" + RexCas_VersionText
        local ros = RexCas_Rollouts()
        for i = 1 to ros.count do addRollout ros[i] rolledUp:(not (RexCas_SectionOpen i))
    )
    on RexCasTools close do for ro in RexCas_Rollouts() do try (removeRollout ro) catch ()
)

RexCasTools.title = RexCas_ToolName

try
(
    RexCas_Load()
    if RexCas_NoUI != true do openUtility RexCasTools
)
catch (RexCas_Error())
