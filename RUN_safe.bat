@echo off
chcp 65001 >nul
setlocal EnableExtensions DisableDelayedExpansion

cd /d "%~dp0"
set "ROOT=%~dp0"
set "GAME_DIR=%ROOT%game"
set "ASSETS_DIR=%GAME_DIR%\assets"
set "GODOT_DIR=%ROOT%godot"
set "TMP_DIR=%ROOT%_setup_tmp"
set "CFG_FILE=%GAME_DIR%\config.cfg"

set "REPO_ZIP_URL=https://github.com/OlegSkalGit/Game_GamesRoom/archive/refs/heads/main.zip"
set "GODOT_VER=4.7.2-stable"
set "GODOT_EXE=%GODOT_DIR%\Godot_v%GODOT_VER%_win64.exe"
set "GODOT_CONSOLE=%GODOT_DIR%\Godot_v%GODOT_VER%_win64_console.exe"
set "GODOT_URL=https://github.com/godotengine/godot/releases/download/%GODOT_VER%/Godot_v%GODOT_VER%_win64.exe.zip"

set "TERRAIN3D_URL=https://github.com/TokisanGames/Terrain3D/releases/download/v1.1.0-stable/Terrain3D_v1.1.0-stable.zip"
set "SKY3D_URL=https://github.com/TokisanGames/Sky3D/releases/download/v2.1.0/Sky3D_v2.1.0.zip"
set "SGT_URL=https://github.com/IcterusGames/SimpleGrassTextured/archive/refs/tags/v2.1.1.zip"
set "COSMO_URL=https://github.com/FrogCosmonaut/cosmo_tree_gen/archive/refs/tags/v1.1.1.zip"
set "T3D_RAW=https://raw.githubusercontent.com/TokisanGames/Terrain3D/main/project/demo/assets"

set "NEED_REPO=0"
set "NEED_IMPORT=0"

where curl.exe >nul 2>&1 || goto :NO_CURL
where tar.exe >nul 2>&1 || goto :NO_TAR

rem ============================================================
rem 1. Download missing repository files from GitHub if absent
rem ============================================================
for %%F in (
    "project.godot"
    "splash.png"
    "lang\en.cfg"
    "lang\uk.cfg"
    "scenes\main.tscn"
    "scenes\self_check.tscn"
    "scripts\main.gd"
    "scripts\autoload\config_manager.gd"
    "scripts\ui\main_menu.gd"
    "scripts\player\race_car.gd"
    "scripts\world\casino_room.gd"
    "scripts\world\race_track.gd"
    "scripts\world\ferris_wheel.gd"
    "scripts\world\sky_clouds.gd"
    "scripts\world\basement_labyrinth.gd"
    "scripts\world\lava_realm.gd"
    "scripts\world\god_rays_effect.gd"
    "scripts\ui\roulette_overlay.gd"
    "scripts\ui\games_map_overlay.gd"
    "scripts\world\minigame_altar_builder.gd"
    "scripts\minigames\minigame_base.gd"
    "scripts\minigames\minigame_host.gd"
    "scripts\minigames\games\game_python3d.gd"
    "scripts\minigames\games\game_volleyball.gd"
    "scripts\minigames\games\game_wolfeggs.gd"
    "scripts\minigames\games\game_plumbing.gd"
    "scripts\minigames\games\game_pong.gd"
    "scripts\minigames\games\game_airhockey.gd"
    "scripts\minigames\games\game_soccer.gd"
    "scripts\minigames\games\game_tanks.gd"
    "scripts\minigames\games\game_chess.gd"
    "scripts\minigames\games\game_checkers.gd"
    "scripts\minigames\games\game_corners.gd"
    "scripts\minigames\games\game_tictactoe.gd"
    "scripts\minigames\games\game_connect4.gd"
    "scripts\minigames\games\game_reversi.gd"
    "scripts\minigames\games\game_billiards.gd"
    "scripts\minigames\games\game_balda.gd"
    "shaders\water_lake.gdshader"
    "shaders\god_rays.glsl"
    "shaders\interactive_plant.gdshader"
    "shaders\balloon_envelope.gdshader"
    "shaders\comet_tail.gdshader"
    "shaders\foliage_wind.gdshader"
    "shaders\minigame_reveal.gdshader"
    "shaders\painting_canvas.gdshader"
    "shaders\searchlight_beam.gdshader"
    "assets\textures\python3d\ground_quantum.png"
    "assets\textures\terrain_2k\meadow_alb_ht.png"
    "assets\textures\pbr_custom\track_asphalt\diff.png"
    "assets\models\generated\grass_tuft.glb"
    "assets\models\generated\f1_car\f1_chassis.glb"
) do (
    if not exist "%GAME_DIR%\%%~F" set "NEED_REPO=1"
)
for %%L in (ar bn de el en es fa fr gu hi id it ja ko mr ms nl pl pt ro ru sw ta te th tl tr uk ur vi zh) do (
    if not exist "%GAME_DIR%\lang\%%L.cfg" set "NEED_REPO=1"
)

if "%NEED_REPO%"=="1" call :FETCH_REPO
if errorlevel 1 goto :FAIL_END
if /i "%~1"=="--repo-only" (
    if exist "%TMP_DIR%" rmdir /s /q "%TMP_DIR%"
    exit /b 0
)

if not exist "%GAME_DIR%\addons" mkdir "%GAME_DIR%\addons"
if not exist "%ASSETS_DIR%" mkdir "%ASSETS_DIR%"
if not exist "%GODOT_DIR%" mkdir "%GODOT_DIR%"

rem ============================================================
rem 2. Ensure Godot Engine 4.7.2-stable (pure cmd + curl + tar)
rem ============================================================
if not exist "%GODOT_EXE%" (
    echo [1/6] Downloading Godot %GODOT_VER%...
    if not exist "%TMP_DIR%" mkdir "%TMP_DIR%"
    call :DL_FILE "%GODOT_URL%" "%TMP_DIR%\godot.zip"
    if errorlevel 1 goto :FAIL_END
    if exist "%TMP_DIR%\godot" rmdir /s /q "%TMP_DIR%\godot"
    mkdir "%TMP_DIR%\godot"
    call :UNZIP "%TMP_DIR%\godot.zip" "%TMP_DIR%\godot"
    if errorlevel 1 goto :FAIL_END
    robocopy "%TMP_DIR%\godot" "%GODOT_DIR%" /E /MOVE /NFL /NDL /NJH /NJS /NP >nul
    if errorlevel 8 goto :FAIL_END
    if not exist "%GODOT_EXE%" goto :FAIL_END
    set "NEED_IMPORT=1"
    echo [OK] Godot %GODOT_VER% ready.
)

rem ============================================================
rem 3. Ensure Godot Addons (pure cmd + curl + tar + cscript)
rem ============================================================
call :INSTALL_ADDON "%TERRAIN3D_URL%" "terrain3d.zip" "terrain_3d" "Terrain3D"
if errorlevel 1 goto :FAIL_END
call :INSTALL_ADDON "%SKY3D_URL%" "sky3d.zip" "sky_3d" "Sky3D"
if errorlevel 1 goto :FAIL_END
call :INSTALL_ADDON "%SGT_URL%" "sgt.zip" "simplegrasstextured" "SimpleGrassTextured"
if errorlevel 1 goto :FAIL_END
call :PATCH_SGT
if errorlevel 1 goto :FAIL_END
call :INSTALL_ADDON "%COSMO_URL%" "cosmo.zip" "cosmo_tree_gen" "CosmoTreeGen"
if errorlevel 1 goto :FAIL_END

rem ============================================================
rem 4. Download missing PBR textures, nature GLTFs & animal GLBs
rem ============================================================
call :FETCH_ALL_ASSETS
if errorlevel 1 goto :FAIL_END

rem ============================================================
rem 5. Ensure default config & import Godot project if updated
rem ============================================================
if not exist "%GAME_DIR%\config.cfg" call :WRITE_DEFAULT_CONFIG
if not exist "%GAME_DIR%\.godot" set "NEED_IMPORT=1"

if "%NEED_IMPORT%"=="1" if exist "%GAME_DIR%\project.godot" (
    echo [Import] Importing project assets and plugins in Godot...
    if exist "%GODOT_CONSOLE%" (
        "%GODOT_CONSOLE%" --headless --path "%GAME_DIR%" --import --quit
    ) else (
        "%GODOT_EXE%" --headless --path "%GAME_DIR%" --import --quit
    )
    if errorlevel 1 goto :FAIL_END
)
call :ENFORCE_ASSET_IMPORTS
if errorlevel 1 goto :FAIL_END

if exist "%TMP_DIR%" rmdir /s /q "%TMP_DIR%"

if /i "%~1"=="--setup-only" exit /b 0

rem ============================================================
rem 6. Pure-cmd Launcher Menu (DX12 / Vulkan / OpenGL 3)
rem    5s auto-launch timer, defaults to last selected mode
rem ============================================================
:MENU
call :GET_DEF_MODE
set "M1=  "
set "M2=  "
set "M3=  "
set "M%DEF_MODE%=* "

cls
echo ======================================================
echo    ДІМ ІГОР / ЛІСОВЕ КАЗИНО - ОБЕРІТЬ РЕЖИМ ЗАПУСКУ
echo ======================================================
echo.
echo %M1%1. DirectX 12 (Forward+)
echo %M2%2. Vulkan (Forward+)
echo %M3%3. OpenGL 3 (Сумісність)
echo   Q. Вихід
echo.
echo   Автозапуск режиму #%DEF_MODE% через 5 с...
echo   Натисніть [1-3] або [Q] для виходу
choice /C 123Q /N /T 5 /D %DEF_MODE%
if errorlevel 4 exit /b 0
if errorlevel 3 goto :LAUNCH_OPENGL
if errorlevel 2 goto :LAUNCH_VULKAN
goto :LAUNCH_DX12

:LAUNCH_DX12
call :SAVE_MODE 1
start "" "%GODOT_EXE%" --path "%GAME_DIR%" --rendering-driver d3d12 --rendering-method forward_plus
exit /b 0

:LAUNCH_VULKAN
call :SAVE_MODE 2
start "" "%GODOT_EXE%" --path "%GAME_DIR%" --rendering-driver vulkan --rendering-method forward_plus
exit /b 0

:LAUNCH_OPENGL
call :SAVE_MODE 3
start "" "%GODOT_EXE%" --path "%GAME_DIR%" --rendering-driver opengl3 --rendering-method gl_compatibility
exit /b 0

rem ============================================================
rem Subroutines (100%% pure cmd / curl / tar / cscript)
rem ============================================================
:FETCH_REPO
echo [Git] Downloading repository from GitHub...
if not exist "%TMP_DIR%" mkdir "%TMP_DIR%"
call :DL_FILE "%REPO_ZIP_URL%" "%TMP_DIR%\repo.zip"
if errorlevel 1 exit /b 1
if exist "%TMP_DIR%\repo" rmdir /s /q "%TMP_DIR%\repo"
mkdir "%TMP_DIR%\repo"
call :UNZIP "%TMP_DIR%\repo.zip" "%TMP_DIR%\repo"
if errorlevel 1 exit /b 1
set "REPO_SRC="
for /d %%D in ("%TMP_DIR%\repo\*") do if not defined REPO_SRC set "REPO_SRC=%%~fD"
if not defined REPO_SRC exit /b 1
if not exist "%GAME_DIR%" mkdir "%GAME_DIR%"
robocopy "%REPO_SRC%\game" "%GAME_DIR%" /E /XC /XN /XO /NFL /NDL /NJH /NJS /NP >nul
if errorlevel 8 exit /b 1
if not exist "%ROOT%README.md" if exist "%REPO_SRC%\README.md" copy /y "%REPO_SRC%\README.md" "%ROOT%README.md" >nul
if not exist "%ROOT%.gitignore" if exist "%REPO_SRC%\.gitignore" copy /y "%REPO_SRC%\.gitignore" "%ROOT%.gitignore" >nul
set "NEED_IMPORT=1"
echo [OK] Repository files ready.
exit /b 0

:INSTALL_ADDON
if exist "%GAME_DIR%\addons\%~3\plugin.cfg" exit /b 0
echo Installing %~4...
if not exist "%TMP_DIR%" mkdir "%TMP_DIR%"
call :DL_FILE "%~1" "%TMP_DIR%\%~2"
if errorlevel 1 exit /b 1
if exist "%TMP_DIR%\%~3" rmdir /s /q "%TMP_DIR%\%~3"
mkdir "%TMP_DIR%\%~3"
call :UNZIP "%TMP_DIR%\%~2" "%TMP_DIR%\%~3"
if errorlevel 1 exit /b 1
set "SRC_ADDON="
for /f "delims=" %%D in ('dir /b /s /ad "%TMP_DIR%\%~3" ^| findstr /i "\\%~3$"') do if not defined SRC_ADDON set "SRC_ADDON=%%D"
if not defined SRC_ADDON (
    echo [ERROR] Addon folder '%~3' not found inside %~2
    exit /b 1
)
if exist "%GAME_DIR%\addons\%~3" rmdir /s /q "%GAME_DIR%\addons\%~3"
robocopy "%SRC_ADDON%" "%GAME_DIR%\addons\%~3" /E /NFL /NDL /NJH /NJS /NP >nul
if errorlevel 8 exit /b 1
set "NEED_IMPORT=1"
echo [OK] %~4 ready.
exit /b 0

:UNZIP
tar.exe -xf "%~1" -C "%~2" >nul 2>&1
if not errorlevel 1 exit /b 0
set "SYSTMP=%TEMP%\gr_unz_%RANDOM%"
if exist "%SYSTMP%" rmdir /s /q "%SYSTMP%"
mkdir "%SYSTMP%"
tar.exe -xf "%~1" -C "%SYSTMP%" >nul 2>&1
if errorlevel 1 goto :UNZIP_SHELL
robocopy "%SYSTMP%" "%~2" /E /MOVE /NFL /NDL /NJH /NJS /NP >nul
if not errorlevel 8 (
    if exist "%SYSTMP%" rmdir /s /q "%SYSTMP%" 2>nul
    exit /b 0
)
:UNZIP_SHELL
if exist "%SYSTMP%" rmdir /s /q "%SYSTMP%" 2>nul
if not exist "%TMP_DIR%" mkdir "%TMP_DIR%"
>  "%TMP_DIR%\unzip.js" echo var fso = new ActiveXObject("Scripting.FileSystemObject");
>> "%TMP_DIR%\unzip.js" echo var sh = new ActiveXObject("Shell.Application");
>> "%TMP_DIR%\unzip.js" echo var zp = fso.GetAbsolutePathName(WScript.Arguments(0));
>> "%TMP_DIR%\unzip.js" echo var dp = fso.GetAbsolutePathName(WScript.Arguments(1));
>> "%TMP_DIR%\unzip.js" echo if (!fso.FolderExists(dp)) fso.CreateFolder(dp);
>> "%TMP_DIR%\unzip.js" echo var zf = sh.NameSpace(zp), df = sh.NameSpace(dp);
>> "%TMP_DIR%\unzip.js" echo if (!zf ^|^| !df) WScript.Quit(1);
>> "%TMP_DIR%\unzip.js" echo df.CopyHere(zf.Items(), 20);
cscript //nologo //E:JScript "%TMP_DIR%\unzip.js" "%~1" "%~2"
exit /b %ERRORLEVEL%

:PATCH_SGT
set "SGT_DIR=%GAME_DIR%\addons\simplegrasstextured"
if exist "%SGT_DIR%\shaders\.gdignore" del /f /q "%SGT_DIR%\shaders\.gdignore"
if exist "%SGT_DIR%\materials\.gdignore" del /f /q "%SGT_DIR%\materials\.gdignore"
set "SGT_GRASS=%SGT_DIR%\grass.gd"
if not exist "%SGT_GRASS%" exit /b 0
findstr /c:"img_size.x)" "%SGT_GRASS%" >nul 2>&1
if errorlevel 1 exit /b 0
if not exist "%TMP_DIR%" mkdir "%TMP_DIR%"
>  "%TMP_DIR%\patch_grass.js" echo var fso = new ActiveXObject("Scripting.FileSystemObject");
>> "%TMP_DIR%\patch_grass.js" echo var p = WScript.Arguments(0);
>> "%TMP_DIR%\patch_grass.js" echo var s = fso.OpenTextFile(p, 1).ReadAll();
>> "%TMP_DIR%\patch_grass.js" echo s = s.replace(/clampi\(int\(trans\.origin\.x \* relx\), 0, img_size\.x\)/g, "clampi(int(trans.origin.x * relx), 0, img_size.x - 1)");
>> "%TMP_DIR%\patch_grass.js" echo s = s.replace(/clampi\(int\(trans\.origin\.z \* relz\), 0, img_size\.y\)/g, "clampi(int(trans.origin.z * relz), 0, img_size.y - 1)");
>> "%TMP_DIR%\patch_grass.js" echo fso.OpenTextFile(p, 2, true).Write(s);
cscript //nologo //E:JScript "%TMP_DIR%\patch_grass.js" "%SGT_GRASS%"
if errorlevel 1 exit /b 1
exit /b 0

:FETCH_ALL_ASSETS
set "ASSET_CHECK=0"
for %%F in (
    "textures\terrain\ground037_alb_ht.png"
    "textures\terrain\rock023_nrm_rgh.png"
    "models\RockA.glb"
    "models\RockC.glb"
    "textures\pbr\forrest_ground_01\diff.jpg"
    "textures\pbr\forrest_ground_01\ao.jpg"
    "textures\pbr\denim_fabric\rough.jpg"
    "textures\pbr\bark_brown\ao.jpg"
    "textures\pbr\bark_pine\diff.jpg"
    "textures\pbr\travertine\diff.jpg"
    "textures\pbr\rock_cliff\diff.jpg"
    "textures\pbr\track_asphalt_base\diff.jpg"
    "models\fern_02\fern_02.gltf"
    "models\dead_tree_trunk\textures\dead_tree_trunk_arm_1k.jpg"
    "models\shrub_01\shrub_01.gltf"
    "models\shrub_01\textures\shrub_01_arm_1k.jpg"
    "models\moss_01\moss_01.gltf"
    "models\animals\Fox.glb"
    "models\animals\animal_fox.glb"
) do (
    if not exist "%ASSETS_DIR%\%%~F" set "ASSET_CHECK=1"
)
if "%ASSET_CHECK%"=="0" goto :FETCH_VERIFY_FULL
echo [Assets] Checking and downloading missing PBR textures, nature GLTFs, and animal GLBs...
:FETCH_VERIFY_FULL

for %%F in (ground037_alb_ht.png ground037_nrm_rgh.png rock023_alb_ht.png rock023_nrm_rgh.png) do (
    call :FETCH "%T3D_RAW%/textures/%%F" "%ASSETS_DIR%\textures\terrain\%%F" || exit /b 1
)
for %%F in (RockA.glb RockB.glb RockC.glb) do (
    call :FETCH "%T3D_RAW%/models/%%F" "%ASSETS_DIR%\models\%%F" || exit /b 1
)

for %%T in (forrest_ground_01 coast_sand_01 marble_01 wood_planks_dirt herringbone_parquet american_walnut_veneer painted_plaster_wall fabric_leather_02 denim_fabric) do (
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/%%T/%%T_diff_2k.jpg" "%ASSETS_DIR%\textures\pbr\%%T\diff.jpg" || exit /b 1
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/%%T/%%T_nor_gl_2k.jpg" "%ASSETS_DIR%\textures\pbr\%%T\nor.jpg" || exit /b 1
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/%%T/%%T_rough_2k.jpg" "%ASSETS_DIR%\textures\pbr\%%T\rough.jpg" || exit /b 1
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/%%T/%%T_ao_2k.jpg" "%ASSETS_DIR%\textures\pbr\%%T\ao.jpg" || exit /b 1
)
call :FETCH_PH_ALIAS bark_brown bark_brown_01 2k || exit /b 1
call :FETCH_PH_ALIAS bark_pine chinese_cedar_bark 2k || exit /b 1
call :FETCH_PH_ALIAS bark_willow bark_willow 2k || exit /b 1

for %%A in (
    "Travertine009 travertine"
    "Concrete034 concrete_clean"
    "RoofingTiles003 roof_slate"
    "Wood049 oak_wood"
    "Leather037 leather_fine"
    "Fabric087 fabric_velvet"
    "Metal055A iron_wrought"
    "Metal009 steel_brushed"
    "Metal041A steel_clean"
    "Carpet016 carpet_rug"
    "Rock058 rock_cliff"
    "Rock064 rock_mossy"
    "Ground068 moss_ground"
    "Asphalt033 track_asphalt_base"
) do (
    call :FETCH_ACG %%~A || exit /b 1
)

for %%M in (fern_02 flower_gazania grass_medium_01 boulder_01 dead_tree_trunk) do (
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Models/gltf/1k/%%M/%%M_1k.gltf" "%ASSETS_DIR%\models\%%M\%%M.gltf" || exit /b 1
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Models/gltf/8k/%%M/%%M.bin" "%ASSETS_DIR%\models\%%M\%%M.bin" || exit /b 1
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/%%M/%%M_diff_1k.jpg" "%ASSETS_DIR%\models\%%M\textures\%%M_diff_1k.jpg" || exit /b 1
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/%%M/%%M_nor_gl_1k.jpg" "%ASSETS_DIR%\models\%%M\textures\%%M_nor_gl_1k.jpg" || exit /b 1
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/%%M/%%M_arm_1k.jpg" "%ASSETS_DIR%\models\%%M\textures\%%M_arm_1k.jpg" || exit /b 1
)

for %%M in (shrub_01 moss_01) do (
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Models/gltf/1k/%%M/%%M_1k.gltf" "%ASSETS_DIR%\models\%%M\%%M.gltf" || exit /b 1
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Models/gltf/4k/%%M/%%M.bin" "%ASSETS_DIR%\models\%%M\%%M.bin" || exit /b 1
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/%%M/%%M_diff_1k.jpg" "%ASSETS_DIR%\models\%%M\textures\%%M_diff_1k.jpg" || exit /b 1
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/%%M/%%M_nor_gl_1k.jpg" "%ASSETS_DIR%\models\%%M\textures\%%M_nor_gl_1k.jpg" || exit /b 1
    call :FETCH "https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/%%M/%%M_arm_1k.jpg" "%ASSETS_DIR%\models\%%M\textures\%%M_arm_1k.jpg" || exit /b 1
)

call :FETCH "https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/main/Models/Fox/glTF-Binary/Fox.glb" "%ASSETS_DIR%\models\animals\Fox.glb" || exit /b 1
call :FETCH "https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/main/Models/Duck/glTF-Binary/Duck.glb" "%ASSETS_DIR%\models\animals\Duck.glb" || exit /b 1
call :FETCH "https://raw.githubusercontent.com/mrdoob/three.js/dev/examples/models/gltf/Stork.glb" "%ASSETS_DIR%\models\animals\Stork.glb" || exit /b 1
call :FETCH "https://raw.githubusercontent.com/mrdoob/three.js/dev/examples/models/gltf/Parrot.glb" "%ASSETS_DIR%\models\animals\Parrot.glb" || exit /b 1
call :FETCH "https://raw.githubusercontent.com/mrdoob/three.js/dev/examples/models/gltf/Flamingo.glb" "%ASSETS_DIR%\models\animals\Flamingo.glb" || exit /b 1
call :FETCH "https://raw.githubusercontent.com/mrdoob/three.js/dev/examples/models/gltf/Horse.glb" "%ASSETS_DIR%\models\animals\Horse.glb" || exit /b 1
call :FETCH "https://raw.githubusercontent.com/Vuena/free-low-poly-animals-cc0/main/GLB/animal_owl.glb" "%ASSETS_DIR%\models\animals\animal_owl.glb" || exit /b 1
call :FETCH "https://raw.githubusercontent.com/Vuena/free-low-poly-animals-cc0/main/GLB/animal_fox.glb" "%ASSETS_DIR%\models\animals\animal_fox.glb" || exit /b 1
exit /b 0

:FETCH_PH_ALIAS
call :FETCH "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/%~3/%~2/%~2_diff_%~3.jpg" "%ASSETS_DIR%\textures\pbr\%~1\diff.jpg" || exit /b 1
call :FETCH "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/%~3/%~2/%~2_nor_gl_%~3.jpg" "%ASSETS_DIR%\textures\pbr\%~1\nor.jpg" || exit /b 1
call :FETCH "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/%~3/%~2/%~2_rough_%~3.jpg" "%ASSETS_DIR%\textures\pbr\%~1\rough.jpg" || exit /b 1
call :FETCH "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/%~3/%~2/%~2_ao_%~3.jpg" "%ASSETS_DIR%\textures\pbr\%~1\ao.jpg" || exit /b 1
exit /b 0

:FETCH_ACG
if exist "%ASSETS_DIR%\textures\pbr\%~2\diff.jpg" if exist "%ASSETS_DIR%\textures\pbr\%~2\nor.jpg" if exist "%ASSETS_DIR%\textures\pbr\%~2\rough.jpg" exit /b 0
echo   -^> %~1_2K-JPG.zip (%~2)
if not exist "%TMP_DIR%" mkdir "%TMP_DIR%"
if exist "%TMP_DIR%\acg_%~1" rmdir /s /q "%TMP_DIR%\acg_%~1"
mkdir "%TMP_DIR%\acg_%~1"
curl.exe -fsSL --retry 3 -A "GameSetup/1.0" "https://ambientcg.com/get?file=%~1_2K-JPG.zip" -o "%TMP_DIR%\acg_%~1.zip"
if errorlevel 1 (
    if exist "%TMP_DIR%\acg_%~1.zip" del /f /q "%TMP_DIR%\acg_%~1.zip"
    if exist "%TMP_DIR%\acg_%~1" rmdir /s /q "%TMP_DIR%\acg_%~1"
    echo [ERROR] Failed downloading ambientCG %~1
    exit /b 1
)
call :UNZIP "%TMP_DIR%\acg_%~1.zip" "%TMP_DIR%\acg_%~1"
if errorlevel 1 exit /b 1
if not exist "%ASSETS_DIR%\textures\pbr\%~2" mkdir "%ASSETS_DIR%\textures\pbr\%~2"
for %%F in ("%TMP_DIR%\acg_%~1\*_Color.*") do copy /y "%%~fF" "%ASSETS_DIR%\textures\pbr\%~2\diff.jpg" >nul
for %%F in ("%TMP_DIR%\acg_%~1\*_NormalGL.*") do copy /y "%%~fF" "%ASSETS_DIR%\textures\pbr\%~2\nor.jpg" >nul
for %%F in ("%TMP_DIR%\acg_%~1\*_Roughness.*") do copy /y "%%~fF" "%ASSETS_DIR%\textures\pbr\%~2\rough.jpg" >nul
for %%F in ("%TMP_DIR%\acg_%~1\*_Metalness.*") do copy /y "%%~fF" "%ASSETS_DIR%\textures\pbr\%~2\metal.jpg" >nul
for %%F in ("%TMP_DIR%\acg_%~1\*_AmbientOcclusion.*") do copy /y "%%~fF" "%ASSETS_DIR%\textures\pbr\%~2\ao.jpg" >nul
rmdir /s /q "%TMP_DIR%\acg_%~1" 2>nul
del /f /q "%TMP_DIR%\acg_%~1.zip" 2>nul
if not exist "%ASSETS_DIR%\textures\pbr\%~2\diff.jpg" exit /b 1
if not exist "%ASSETS_DIR%\textures\pbr\%~2\nor.jpg" exit /b 1
set "NEED_IMPORT=1"
exit /b 0

:FETCH
if exist "%~2" exit /b 0
if not exist "%~dp2." mkdir "%~dp2"
echo   -^> %~nx2
curl.exe -fsSL --retry 3 "%~1" -o "%~2.part"
if errorlevel 1 (
    if exist "%~2.part" del /f /q "%~2.part"
    echo [ERROR] Failed downloading %~1
    exit /b 1
)
move /y "%~2.part" "%~2" >nul
set "NEED_IMPORT=1"
exit /b 0

:DL_FILE
setlocal
set "DL_URL=%~1"
set "DL_OUT=%~2"
set "DL_HDR=%TMP_DIR%\dl_hdr.txt"
set "DL_JS=%TMP_DIR%\dl.js"
if not exist "%TMP_DIR%" mkdir "%TMP_DIR%"
>  "%DL_JS%" echo var fso = new ActiveXObject("Scripting.FileSystemObject");
>> "%DL_JS%" echo var sh = new ActiveXObject("WScript.Shell");
>> "%DL_JS%" echo var u = WScript.Arguments(0), o = WScript.Arguments(1), h = WScript.Arguments(2);
>> "%DL_JS%" echo var part = o + ".part";
>> "%DL_JS%" echo try { if (fso.FileExists(part)) fso.DeleteFile(part, true); } catch (e) {}
>> "%DL_JS%" echo try { if (fso.FileExists(h)) fso.DeleteFile(h, true); } catch (e) {}
>> "%DL_JS%" echo var ex = sh.Exec('curl.exe -fsSL --retry 3 -D "' + h + '" "' + u + '" -o "' + part + '"');
>> "%DL_JS%" echo var t0 = new Date().getTime(), pos = 0, dir = 1, barW = 18, pill = 5, maxW = 48;
>> "%DL_JS%" echo function padR(s, n) { while (s.length ^< n) s += " "; return s.length ^> n ? s.substr(0, n) : s; }
>> "%DL_JS%" echo function fmt1(x) { return (Math.round(x * 10) / 10).toFixed(1); }
>> "%DL_JS%" echo function rep(c, n) { var s = ""; for (var i = 0; i ^< n; i++) s += c; return s; }
>> "%DL_JS%" echo function getTot() {
>> "%DL_JS%" echo   try {
>> "%DL_JS%" echo     if (!fso.FileExists(h)) return 0;
>> "%DL_JS%" echo     var f = fso.OpenTextFile(h, 1); var raw = f.ReadAll(); f.Close();
>> "%DL_JS%" echo     var bl = raw.split(/\r?\n\r?\n/);
>> "%DL_JS%" echo     for (var i = bl.length - 1; i ^>= 0; i--) {
>> "%DL_JS%" echo       if (bl[i].replace(/\s+/g, "").length === 0) continue;
>> "%DL_JS%" echo       var m = bl[i].match(/^content-length:\s*(\d+)/im);
>> "%DL_JS%" echo       return m ? parseInt(m[1], 10) : 0;
>> "%DL_JS%" echo     }
>> "%DL_JS%" echo   } catch (e) {}
>> "%DL_JS%" echo   return 0;
>> "%DL_JS%" echo }
>> "%DL_JS%" echo while (ex.Status === 0) {
>> "%DL_JS%" echo   WScript.Sleep(110);
>> "%DL_JS%" echo   var got = 0; try { if (fso.FileExists(part)) got = fso.GetFile(part).Size; } catch (e) {}
>> "%DL_JS%" echo   var tot = getTot(), mb = got / 1048576.0, sec = Math.max(0.1, (new Date().getTime() - t0) / 1000.0);
>> "%DL_JS%" echo   if (tot ^> 1024) {
>> "%DL_JS%" echo     var frac = Math.min(1.0, got / tot), fill = Math.round(frac * barW), pct = Math.round(frac * 100);
>> "%DL_JS%" echo     var ps = (pct ^< 10 ? "  " : (pct ^< 100 ? " " : "")) + pct + String.fromCharCode(37);
>> "%DL_JS%" echo     WScript.StdOut.Write("\r" + padR("  [" + rep("#", fill) + rep("-", barW - fill) + "] " + ps + " " + fmt1(mb) + "/" + fmt1(tot / 1048576.0) + " MB", maxW));
>> "%DL_JS%" echo   } else {
>> "%DL_JS%" echo     var tr = []; for (var j = 0; j ^< barW; j++) tr.push(j ^>= pos ^&^& j ^< pos + pill ? "=" : "-");
>> "%DL_JS%" echo     pos += dir; if (pos ^>= barW - pill) { pos = barW - pill; dir = -1; } else if (pos ^<= 0) { pos = 0; dir = 1; }
>> "%DL_JS%" echo     var ms = fmt1(mb); while (ms.length ^< 5) ms = " " + ms;
>> "%DL_JS%" echo     WScript.StdOut.Write("\r" + padR("  [" + tr.join("") + "] " + ms + " MB (" + fmt1(mb / sec) + " MB/s)", maxW));
>> "%DL_JS%" echo   }
>> "%DL_JS%" echo }
>> "%DL_JS%" echo if (ex.ExitCode !== 0) {
>> "%DL_JS%" echo   WScript.StdOut.Write("\r" + padR("", maxW) + "\r");
>> "%DL_JS%" echo   try { var er = ex.StdErr.ReadAll(); if (er) WScript.StdErr.WriteLine(er.replace(/\s+$/, "")); } catch (e) {}
>> "%DL_JS%" echo   WScript.Quit(ex.ExitCode);
>> "%DL_JS%" echo }
>> "%DL_JS%" echo var gf = 0; try { if (fso.FileExists(part)) gf = fso.GetFile(part).Size; } catch (e) {}
>> "%DL_JS%" echo var mbf = gf / 1048576.0, sf = Math.max(0.1, (new Date().getTime() - t0) / 1000.0);
>> "%DL_JS%" echo WScript.StdOut.WriteLine("\r" + padR("  [" + rep("#", barW) + "] 100" + String.fromCharCode(37) + " " + fmt1(mbf) + " MB (" + fmt1(mbf / sf) + " MB/s)", maxW));
>> "%DL_JS%" echo WScript.Quit(0);
cscript //nologo //E:JScript "%DL_JS%" "%DL_URL%" "%DL_OUT%" "%DL_HDR%"
if errorlevel 1 (
    if exist "%DL_OUT%.part" del /f /q "%DL_OUT%.part"
    if exist "%DL_HDR%" del /f /q "%DL_HDR%"
    endlocal & exit /b 1
)
if exist "%DL_HDR%" del /f /q "%DL_HDR%"
move /y "%DL_OUT%.part" "%DL_OUT%" >nul
endlocal
exit /b 0

:WRITE_DEFAULT_CONFIG
>  "%GAME_DIR%\config.cfg" echo [graphics]
>> "%GAME_DIR%\config.cfg" echo render_scale=0.75
>> "%GAME_DIR%\config.cfg" echo antialiasing=1
>> "%GAME_DIR%\config.cfg" echo shadows=1
>> "%GAME_DIR%\config.cfg" echo view_distance=0.65
>> "%GAME_DIR%\config.cfg" echo lod_detail=0.55
>> "%GAME_DIR%\config.cfg" echo tree_density=1.0
>> "%GAME_DIR%\config.cfg" echo foliage_density=1.0
>> "%GAME_DIR%\config.cfg" echo terrain_detail=0
>> "%GAME_DIR%\config.cfg" echo gi_quality=0
>> "%GAME_DIR%\config.cfg" echo ssr_quality=0
>> "%GAME_DIR%\config.cfg" echo ssao_quality=0
>> "%GAME_DIR%\config.cfg" echo ssil_quality=0
>> "%GAME_DIR%\config.cfg" echo volumetric_fog=0
>> "%GAME_DIR%\config.cfg" echo glow_quality=1
>> "%GAME_DIR%\config.cfg" echo god_rays=1
>> "%GAME_DIR%\config.cfg" echo clouds_quality=1
>> "%GAME_DIR%\config.cfg" echo weather_mode=0
>> "%GAME_DIR%\config.cfg" echo day_time_mode=0
>> "%GAME_DIR%\config.cfg" echo day_duration_min=28.0
>> "%GAME_DIR%\config.cfg" echo.
>> "%GAME_DIR%\config.cfg" echo [display]
>> "%GAME_DIR%\config.cfg" echo width=1920
>> "%GAME_DIR%\config.cfg" echo height=1080
>> "%GAME_DIR%\config.cfg" echo window_mode=0
>> "%GAME_DIR%\config.cfg" echo vsync=1
>> "%GAME_DIR%\config.cfg" echo max_fps=0
>> "%GAME_DIR%\config.cfg" echo show_fps=false
>> "%GAME_DIR%\config.cfg" echo language="en"
>> "%GAME_DIR%\config.cfg" echo.
>> "%GAME_DIR%\config.cfg" echo [audio]
>> "%GAME_DIR%\config.cfg" echo master_volume=0.8
>> "%GAME_DIR%\config.cfg" echo.
>> "%GAME_DIR%\config.cfg" echo [launcher]
>> "%GAME_DIR%\config.cfg" echo renderer_mode=1
exit /b 0

:GET_DEF_MODE
set "DEF_MODE=1"
set "HAS_LAUNCHER_CFG=0"
if not exist "%CFG_FILE%" goto :GET_DEF_FALLBACK
call :WRITE_CFG_JS
for /f "usebackq delims=" %%M in (`cscript //nologo //E:JScript "%CFG_JS%" get "%CFG_FILE%"`) do (
    if "%%M"=="1" set "DEF_MODE=1"& set "HAS_LAUNCHER_CFG=1"
    if "%%M"=="2" set "DEF_MODE=2"& set "HAS_LAUNCHER_CFG=1"
    if "%%M"=="3" set "DEF_MODE=3"& set "HAS_LAUNCHER_CFG=1"
)
if exist "%CFG_JS%" del /f /q "%CFG_JS%" 2>nul
:GET_DEF_FALLBACK
if "%HAS_LAUNCHER_CFG%"=="0" if exist "%ROOT%.run_mode" set /p DEF_MODE=<"%ROOT%.run_mode"
set "DEF_MODE=%DEF_MODE: =%"
if not "%DEF_MODE%"=="1" if not "%DEF_MODE%"=="2" if not "%DEF_MODE%"=="3" set "DEF_MODE=1"
exit /b 0

:SAVE_MODE
if not exist "%CFG_FILE%" call :WRITE_DEFAULT_CONFIG
call :WRITE_CFG_JS
cscript //nologo //E:JScript "%CFG_JS%" set "%CFG_FILE%" "%~1" >nul
if exist "%CFG_JS%" del /f /q "%CFG_JS%" 2>nul
if exist "%ROOT%.run_mode" del /f /q "%ROOT%.run_mode" 2>nul
exit /b 0

:WRITE_CFG_JS
set "CFG_JS=%TEMP%\gamesroom_cfg_%RANDOM%.js"
>  "%CFG_JS%" echo var op = WScript.Arguments(0), p = WScript.Arguments(1), nm = WScript.Arguments.length == 3 ? WScript.Arguments(2) : "1";
>> "%CFG_JS%" echo function readU(f) { var s = new ActiveXObject("ADODB.Stream"); s.Type = 2; s.Charset = "utf-8"; s.Open(); s.LoadFromFile(f); var t = s.ReadText(); s.Close(); return t; }
>> "%CFG_JS%" echo function writeU(f, t) {
>> "%CFG_JS%" echo   var st = new ActiveXObject("ADODB.Stream"), out = new ActiveXObject("ADODB.Stream");
>> "%CFG_JS%" echo   st.Type = 2; st.Charset = "utf-8"; st.Open(); st.WriteText(t); st.Position = 0; st.Type = 1;
>> "%CFG_JS%" echo   out.Type = 1; out.Open();
>> "%CFG_JS%" echo   if (t.length != 0) { st.Position = 3; st.CopyTo(out); }
>> "%CFG_JS%" echo   out.SaveToFile(f, 2); out.Close(); st.Close();
>> "%CFG_JS%" echo }
>> "%CFG_JS%" echo function scanQ(s, q) {
>> "%CFG_JS%" echo   var bs = String.fromCharCode(92), dq = String.fromCharCode(34);
>> "%CFG_JS%" echo   for (var i = 0; i ^< s.length; i++) {
>> "%CFG_JS%" echo     var c = s.charAt(i);
>> "%CFG_JS%" echo     if (c == bs) { i++; continue; }
>> "%CFG_JS%" echo     if (q == 0) if (c == ";") break;
>> "%CFG_JS%" echo     if (c == dq) q = 1 - q;
>> "%CFG_JS%" echo   }
>> "%CFG_JS%" echo   return q;
>> "%CFG_JS%" echo }
>> "%CFG_JS%" echo var txt = readU(p), lcr = txt.indexOf("\r\n") != -1 ? "\r" : "", ls = txt.split("\n");
>> "%CFG_JS%" echo var inL = 0, inQ = 0, wrote = 0, found = "0", out = [];
>> "%CFG_JS%" echo for (var i = 0; i ^< ls.length; i++) {
>> "%CFG_JS%" echo   var raw = ls[i], cr = "";
>> "%CFG_JS%" echo   if (raw.length != 0) if (raw.charAt(raw.length - 1) == "\r") { cr = "\r"; raw = raw.substr(0, raw.length - 1); }
>> "%CFG_JS%" echo   if (inQ == 0) if (/^^\s*\[[^^\]]+\]\s*$/.test(raw)) {
>> "%CFG_JS%" echo     if (op == "set") if (inL == 1) if (wrote == 0) {
>> "%CFG_JS%" echo       var b = out.length != 0 ? (out[out.length - 1] == "" ? 1 : (out[out.length - 1] == "\r" ? 1 : 0)) : 0;
>> "%CFG_JS%" echo       var prev = b == 1 ? out.pop() : ""; out.push("renderer_mode=" + nm + lcr); if (b == 1) out.push(prev); wrote = 1;
>> "%CFG_JS%" echo     }
>> "%CFG_JS%" echo     inL = /^^\s*\[launcher\]\s*$/i.test(raw) ? 1 : 0; out.push(raw + cr); continue;
>> "%CFG_JS%" echo   }
>> "%CFG_JS%" echo   if (inQ == 0) if (inL == 1) {
>> "%CFG_JS%" echo     if (op == "get") { var m = raw.match(/^^\s*renderer_mode\s*=\s*([123])\b/i); if (m) found = m[1]; }
>> "%CFG_JS%" echo     else if (/^^\s*renderer_mode\s*=/i.test(raw)) { out.push("renderer_mode=" + nm + cr); wrote = 1; continue; }
>> "%CFG_JS%" echo   }
>> "%CFG_JS%" echo   inQ = scanQ(raw, inQ); out.push(raw + cr);
>> "%CFG_JS%" echo }
>> "%CFG_JS%" echo if (op == "get") WScript.Echo(found);
>> "%CFG_JS%" echo else if (op == "set") {
>> "%CFG_JS%" echo   if (wrote == 0) {
>> "%CFG_JS%" echo     var tail = out.length != 0 ? out[out.length - 1] : "";
>> "%CFG_JS%" echo     var hadTrail = out.length != 0 ? (tail == "" ? 1 : (tail == "\r" ? 1 : 0)) : 0;
>> "%CFG_JS%" echo     if (hadTrail == 1) out.pop();
>> "%CFG_JS%" echo     if (inL == 0) { if (out.length != 0) if (out[out.length - 1] != "") if (out[out.length - 1] != "\r") out.push(lcr); out.push("[launcher]" + lcr); }
>> "%CFG_JS%" echo     out.push("renderer_mode=" + nm + lcr);
>> "%CFG_JS%" echo     if (hadTrail == 1) out.push(lcr);
>> "%CFG_JS%" echo   }
>> "%CFG_JS%" echo   writeU(p, out.join("\n"));
>> "%CFG_JS%" echo }
exit /b 0

:ENFORCE_ASSET_IMPORTS
if not exist "%ASSETS_DIR%" exit /b 0
set "IMP_JS=%TEMP%\gamesroom_imp_%RANDOM%.js"
>  "%IMP_JS%" echo var fso = new ActiveXObject("Scripting.FileSystemObject"), root = WScript.Arguments(0), changed = 0;
>> "%IMP_JS%" echo function readU(f) { var s = new ActiveXObject("ADODB.Stream"); s.Type = 2; s.Charset = "utf-8"; s.Open(); s.LoadFromFile(f); var t = s.ReadText(); s.Close(); return t; }
>> "%IMP_JS%" echo function writeU(f, t) {
>> "%IMP_JS%" echo   var st = new ActiveXObject("ADODB.Stream"), out = new ActiveXObject("ADODB.Stream");
>> "%IMP_JS%" echo   st.Type = 2; st.Charset = "utf-8"; st.Open(); st.WriteText(t); st.Position = 0; st.Type = 1;
>> "%IMP_JS%" echo   out.Type = 1; out.Open();
>> "%IMP_JS%" echo   if (t.length != 0) { st.Position = 3; st.CopyTo(out); }
>> "%IMP_JS%" echo   out.SaveToFile(f, 2); out.Close(); st.Close();
>> "%IMP_JS%" echo }
>> "%IMP_JS%" echo function walk(dir) {
>> "%IMP_JS%" echo   var fc = new Enumerator(dir.Files);
>> "%IMP_JS%" echo   for (; !fc.atEnd(); fc.moveNext()) {
>> "%IMP_JS%" echo     var f = fc.item(), nm = f.Name, p = f.Path;
>> "%IMP_JS%" echo     if (/\.(png^|jpg^|jpeg^|webp^|tga)\.import$/i.test(nm)) {
>> "%IMP_JS%" echo       var txt = readU(p);
>> "%IMP_JS%" echo       var out = txt.replace(/compress\/mode=\d+/g, "compress/mode=2").replace(/mipmaps\/generate=\w+/g, "mipmaps/generate=true");
>> "%IMP_JS%" echo       if (/^^(nor\.(jpg^|png)^|.*_(nor^|normal)\.(jpg^|png)^|.*_nor_gl_\d+k\.(jpg^|png))\.import$/i.test(nm)) if (!(/coast_sand_01^|forrest_ground_01/i.test(p))) out = out.replace(/compress\/normal_map=\d+/g, "compress/normal_map=1");
>> "%IMP_JS%" echo       if (/^^animal_(fox^|owl)_animal_(fox^|owl)_albedo\.png\.import$/i.test(nm)) out = out.replace(/process\/size_limit=\d+/g, "process/size_limit=1024");
>> "%IMP_JS%" echo       if (out != txt) { writeU(p, out); changed++; }
>> "%IMP_JS%" echo     }
>> "%IMP_JS%" echo   }
>> "%IMP_JS%" echo   var sc = new Enumerator(dir.SubFolders);
>> "%IMP_JS%" echo   for (; !sc.atEnd(); sc.moveNext()) walk(sc.item());
>> "%IMP_JS%" echo }
>> "%IMP_JS%" echo walk(fso.GetFolder(root));
>> "%IMP_JS%" echo WScript.Echo(changed);
set "IMP_CHANGED=0"
for /f "usebackq delims=" %%C in (`cscript //nologo //E:JScript "%IMP_JS%" "%ASSETS_DIR%"`) do set "IMP_CHANGED=%%C"
set "IMP_RC=%ERRORLEVEL%"
if exist "%IMP_JS%" del /f /q "%IMP_JS%" 2>nul
if not "%IMP_RC%"=="0" exit /b 1
if not "%IMP_CHANGED%"=="0" if exist "%GAME_DIR%\project.godot" (
    echo [Import] Applying VRAM texture compression to %IMP_CHANGED% asset imports...
    if exist "%GODOT_CONSOLE%" (
        "%GODOT_CONSOLE%" --headless --path "%GAME_DIR%" --import --quit
    ) else (
        "%GODOT_EXE%" --headless --path "%GAME_DIR%" --import --quit
    )
    if errorlevel 1 exit /b 1
)
exit /b 0

:NO_CURL
echo [ERROR] curl.exe not found (Windows 10 1803+ / Windows 11 required).
goto :FAIL_END

:NO_TAR
echo [ERROR] tar.exe not found (Windows 10 1803+ / Windows 11 required).
goto :FAIL_END

:FAIL_END
echo [ERROR] Setup or launch failed.
if not defined NO_PAUSE pause
exit /b 1
