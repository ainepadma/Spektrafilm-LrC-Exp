# Spektrafilm LrC-Exp

[简体中文](README.md) · **English**

Select photos and make your initial adjustments in Lightroom Classic on Windows, then choose film and paper, inspect the print, and export a batch in a landscape workspace. The current release is **0.7.0**. The workspace uses Windows PowerShell 5.1 and WPF.

![English workspace showing a warm-white border around the coffee print on the left, the language and film controls on the right, and three photos in the filmstrip below.](docs/images/workspace-en.png)

The English workspace in 0.7.0 shows Kodak Portra 400 paired with Kodak Portra Endura paper. The margin is set to 3.5% of the short edge.

## What's new in 0.7.0

**Interface language.** On first launch, the workspace follows Lightroom Classic’s interface language. It displays Simplified Chinese when Lightroom Classic uses Chinese and English for all other languages. Choose **English** or **简体中文** under **语言 / Language** at the top of the right sidebar to switch manually. The plug-in remembers your choice. Select **Match Lightroom Classic** to restore automatic selection.

Open **Film samples** or **Paper samples** in the right sidebar to compare stocks on the current photo. Only the visible samples load as you scroll. Click one to render the selected recipe in the main preview. Film samples use the current paper when compatible. Switching between color and black-and-white selects a compatible paper, and reversal film uses a direct scan. Samples show the fast color simulation. Use the main preview to judge grain, halation, borders and watermarks.

![The sidebar compares HP5 Plus, Gold 200 and Portra 400 on the same coffee photo. The main preview shows the selected Portra 400 print with a warm-white border.](docs/images/stock-swatches-en.png)

Full simulation can cache the developed negative. Changing the paper, print brightness or filtration can then start directly at the printing stage. Each render process can keep up to two negatives. The cache adapts to available Windows memory and tops out at 1.5 GiB in total. A 33 MP negative uses about 755 MiB. Under memory pressure, the engine releases the cache and completes the render directly. The export log also records the time Lightroom Classic spends preparing the intermediate TIFF.

The 100% inspection view and full-size export generate grain at the same source-image coordinates. Move the inspection area to compare texture where two crops overlap. Use the same film recipe and export at the original image dimensions for this comparison.

## Installation and updates

Download and extract the complete Windows x64 release archive. Open the extracted `Spektrafilm-LrC-Exp` folder and run the setup script from PowerShell. The first installation downloads Python 3.13 and the rendering dependencies. [Download v0.7.0 for Windows x64](https://github.com/ainepadma/Spektrafilm-LrC-Exp/releases/download/v0.7.0/Spektrafilm-LrC-Exp-v0.7.0-Windows-x64.zip)

```powershell
.\scripts\setup.ps1
```

If you need a proxy, pass `-Proxy http://127.0.0.1:PORT` to the script, replacing `PORT` with your port number. In Lightroom Classic, open **File → Plug-in Manager** and add `Spektrafilm.lrplugin`. Keep `workspace`, `assets`, `bridge` and `.venv` beside the plug-in directory. Open **File → Plug-in Extras → Spektrafilm · Film Simulation**. The menu uses Lightroom Classic’s own language.

Close the old workspace before updating. If you extract the release into the existing installation directory, reload the plug-in in the Plug-in Manager. If you extract to a new location, add the plug-in from that location. The first export may compile CPU kernels. The setup script can compile them in advance.

## Workspace

The workspace uses dark controls throughout. The photo appears on the left and the filmstrip below it. The right sidebar holds film and paper selection, borders, development and printing controls, synchronization, the output folder and the export log. You can enter or paste an absolute output path.

The plug-in asks Lightroom Classic for a 16-bit rendition sized to the physical pixels available in the preview area, accounting for Windows display scaling. It then renders a lossless PNG. Resizing the window updates the preview resolution, up to 4096 pixels on the long edge. Full simulation retains grain and halation. Fast color uses the corresponding color recipe. The main preview and regular exports use the same finishing steps for paper borders and film gates. When you change only the border, date imprint or gate on a single photo, the engine can reuse the simulated image.

## Film and darkroom controls

While you drag a slider in the right sidebar, the canvas shows a draft calculated from an input up to 800 pixels on the long edge. When you release the slider, the plug-in renders the high-resolution preview at the display size. The 100% inspection view and exports use their own rendering paths.

![The same portrait as the original, a Kodak Portra 400 color print and an Ilford HP5 Plus black-and-white print.](docs/images/film-stocks.png)

- **Film and paper.** The catalog contains 25 camera films and 9 print media, including black-and-white silver-gelatin materials, color negative and reversal films, and motion-picture print stocks. The paper list follows the film stock. Selecting a film from the list gives priority to its recommended paper. Reversal film uses a direct scan, and you can enable direct scanning for negatives.
- **Development and printing.** Adjust film exposure, print brightness, yellow and magenta filtration, and preflash. Set the film format in millimeters. Full simulation includes grain, halation, the anti-halation layer, emulsion scatter, highlight boost, dye coupling and paper glare. Fast color builds a lookup table for a fixed recipe, useful for batches where color and tone are the priority.
- **Print grading.** Adjust exposure, contrast, saturation, and the black and white points after simulation. Add, select, move or delete points on the RGB, luminance and individual red, green and blue curves. Adjust hue, saturation and luminance separately for the whole print, shadows, midtones and highlights.
- **Exposure latitude.** Compare the neutral-step responses of the direct film scan and the film-and-paper combination with the scene brightness of the current photo. The media range covers 5%–95% of the simulated response. The scene range spans the 1st to 99th brightness percentiles, with 18% gray at 0 EV. Apply the measured suggestion or adjust highlight and shadow recovery manually. These estimates apply to the current recipe.

## Browsing and per-photo recipes

- **Save a film recipe.** Under **Film recipes**, name and save the current film, paper, simulation mode, grain, curves, color grading, borders and other finishing settings. Apply a saved recipe to the current photo or to the Lightroom Classic selection. Saving under an existing name updates that recipe. **Output presets** hold the destination, file format and naming rules.
- **Compare two prints.** Once the high-resolution preview is ready, click **Pin as A**, then change the film, paper or another setting. The left side keeps the pinned print and the right side shows the current B. Move the divider to compare the same part of the photo. End the comparison to show only the current print. Changing photos or entering the original, histogram or inspection view ends the comparison. Exports use the current recipe.
- With one photo selected, browse the current Lightroom Classic filter results. With several selected, browse within the selection. Step between photos, page through the filmstrip or click a thumbnail. Refresh the preview after changing exposure or crop in Lightroom Classic.
- Use the comparison and histogram controls to inspect the Lightroom-adjusted image, the film result or a split view. At 100%, the plug-in retrieves a full-size TIFF and sends the selected region plus a margin for optical effects to the engine. The main canvas displays a single sRGB film result during inspection. Return to the finished print to see the whole image with its border, layout and date imprint.
- Film, paper and darkroom changes are saved per photo in `.runtime/photo-recipes`. Records use the Lightroom Classic catalog path and photo ID, including virtual copies. Moving or renaming the catalog requires reassociating the recipes. Choose parameter groups when copying, pasting to the current photo or synchronizing the selection.
- Batch export uses each photo’s saved recipe. Photos without individual edits inherit the current recipe. The workspace reuses one rendering process while open. The first render may load the engine or compile numerical kernels.

![100% inspection with the original on the left of the divider, the film simulation on the right, and the RGB histogram in the sidebar.](docs/images/inspection-en.png)

Choose **100%** and the split view, then move the divider to compare the same detail. The left half of the cup rim is the original. The right half shows Kodak Tri-X 400 on Ilford Multigrade IV RC paper. The histogram measures the film result in this region.

## Paper borders, film edges and half frames

Choose **Instant · Warm color** for Kodak Portra 400, a Portra Endura print and a warm-white border. **Instant · Black & white** pairs Ilford HP5 Plus 400 with a Multigrade IV RC print and a white border. Both use existing stock simulations for an instant-print look. They preserve the photo’s composition and turn off direct scan and the film gate. The top and side margins default to 6% of the short edge. The bottom margin is three times the top. Adjust the width or paper color, or switch back to equal margins on all four sides.

![Two instant-style prints of the same coffee photo. Warm color with a warm-white border is on the left, black and white with a white border on the right.](docs/images/instant-pair.jpg)

With the wide-bottom instant border selected, keep the original aspect ratio or choose a 1:1 square. The crop position moves along the image’s long axis, horizontally for landscape and vertically for portrait. The crop applies to the whole image, including its gate or paired layout, before adding the paper border.

Type a single-line caption and press Enter to center it in the bottom margin. Use `{date}` to insert the photo’s capture date. If no date is available, that part stays blank. Film recipes can store the framing, crop position and caption. Choose an installed Windows TrueType or OpenType font, including font collections. Choose a font with Chinese glyphs for a Chinese caption.

### Custom watermarks

Expand the watermark section in the sidebar. For text, enter a signature, choose a font and set a color such as `#FFFFFF`. The `{date}` placeholder inserts the capture date here too. For an image, paste the full path to a transparent PNG and press Enter. Position either watermark in a corner or at the center, then adjust its size and opacity. Watermarks scale to the final print dimensions and appear in the preview and regular exports.

Film recipes store the font and PNG path. When moving a recipe to a different computer, install the font and point it to a local copy of the PNG. Cineon output omits watermarks.

![The same coffee print without a border, with a warm-white paper border, and with a perforated 35 mm film edge inside the paper border.](docs/images/paper-border.png)

The middle example has a 3.5% warm-white margin. The print on the right adds 35 mm perforations, the stock name and a frame number inside that margin.

- **Paper border.** Choose bright white, warm white, black or a custom color. Automatic print borders use warm white. Each side defaults to 3.5% of the short edge before framing, adjustable from 0% to 30%. Older per-photo recipes without a border setting also use automatic mode. Direct film scans default to no border, but you can choose a paper color explicitly. The exported dimensions and requested long edge include the border. Cineon preserves its density encoding.
- **Film edges.** Choose 35 mm (135), half frame, XPan or one of several 120 gates. Adjust perforations, stock markings, frame numbers, edge fog and light leaks. The plug-in draws the gate and markings, and crops the image to the selected gate’s aspect ratio.
- **Date back.** Use a date imprint independently of the gate. Print the capture date or the shutter speed, aperture and focal length. Adjust position, character size, brightness and margin. A missing capture date leaves the date blank.
- **Half-frame pairs.** Place two photos horizontally or vertically. Each frame has independent exposure, zoom and positioning, with adjustable spacing between the frames. A multiple selection is processed in consecutive pairs, and each photo keeps its own recipe. The export log marks an unpaired final photo as skipped.

## Export

You can queue an export while the preview renders. Each click captures the current photo or selection, its film recipes and the output settings. Batches run in the order they were queued. Continue browsing or grading, or pick a new output folder for the next batch. Stopping after the current item allows it to finish and cancels the remaining queue. Keep the workspace open while the queue runs. Lightroom adjustments are read when Lightroom Classic renders the intermediate TIFF.

Named output presets can store the folder, format, JPEG quality, custom long edge, color space and filename template. Supported tokens are `{name}`, `{film}`, `{paper}` and `{date}`. When a file exists, append a suffix, skip the file or overwrite it. The default destination is `exports` in the project directory. The export log shows the result for each item.

Regular exports support JPEG, 8-bit PNG and 8- or 16-bit TIFF in sRGB, Display P3 or ProPhoto RGB. The engine receives a 16-bit ProPhoto RGB intermediate from Lightroom Classic, produces pixels in the selected output space and embeds the matching ICC profile. The export does not copy the source’s complete EXIF, IPTC or XMP metadata.

Full simulation uses parallel CPU kernels for grain and scanner color response. The grain follows the model’s statistical distribution, although individual grain patterns can differ from older versions. Fast color applies compiled interpolation and grading at the original image dimensions. Render time depends on image size, first-run initialization, recipe settings and Lightroom Classic’s TIFF preparation.

For consecutive exports in one workspace, the plug-in retains up to four intermediate TIFFs with a combined limit of 384 MiB. It checks the photo, edit time, source file state and requested output size before reuse. Refreshing the preview clears this cache. The export log reports Lightroom rendition time separately from rendering and writing the finished file.

Cineon DI encodes developed negative density logarithmically in a single 16-bit TIFF. Reference black is 95 and reference white is 685 on the 10-bit Cineon scale. The codes are scaled to 16 bits and stored without a display ICC profile. Interpret the TIFF as Cineon Log in compatible grading software. This path uses the negative density directly and bypasses printing, film edges and paired layouts. A pixel-by-pixel comparison with the reference application remains to be done.

## Tests and credits

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s tests -p "test_*.py"
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\tests\test_workspace_recipes.ps1
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\tests\test_workspace_sidebar.ps1
```

Python tests use synthetic images to cover physical recipes, black-and-white response, local inspection, preview sizing, wide-gamut color, paired layouts, Cineon, accelerated kernels and file output. Run the `tests/test_*.lua` scripts with Lua 5.1 from the project root to exercise workspace behavior, recipes, photo selection and export caching. Renderer error logs are in `.runtime/logs`.

Rachel Michetti photographed the coffee sample and released it under CC0. The film comparison uses NASA’s public-domain portrait of astronaut Eileen Collins. This project rendered the film effects in the examples. [Coffee photo](https://scikit-image.org/docs/stable/api/skimage.data.html#skimage.data.coffee) · [Original NASA portrait](https://flic.kr/p/r9qvLn)

Andrea Volpato developed the simulation engine. The project pins it to commit `3bb2c2d`. [spektrafilm](https://github.com/andreavolpato/spektrafilm)

Thanks to jphsmuszxdwsqhndgvg for sharing an English translation of v0.6.0. [Issue #1](https://github.com/ainepadma/Spektrafilm-LrC-Exp/issues/1)

Additional film and paper data comes from SpektraLab Windows 1.3.1 at commit `ee800f7`. The original JSON files and provenance notes are in `assets/stocks`. CineStill 800T uses Vision3 500T data and adjusts the anti-halation layer. The four additional black-and-white films and Ilford paper use the separate product profiles from that release. [Upstream data and attribution](https://github.com/YZH2006517/SpektraLab-Windows-NANATATA/blob/ee800f74bb621019969cf1da1d828e61ed08e944/engine/resources_product/NOTICE.md)

Lightroom integration uses the Adobe Lightroom Classic SDK. [Adobe developer documentation](https://developer.adobe.com/lightroom-classic/)

## License

ainepadma licenses the code and documentation they authored for this project under the MIT License. This includes their original work on the Lightroom Classic plug-in, workspace interface, and rendering bridge. The grant also covers those contributions as published in v0.6.0. When distributing copies or substantial portions, retain the copyright and MIT permission notices. [MIT License](LICENSE) · [v0.6.0 source](https://github.com/ainepadma/Spektrafilm-LrC-Exp/tree/v0.6.0)

Third-party materials retain their own terms. The spektrafilm engine uses GPLv3. Its original film and paper profiles and LUTs derived directly from them use CC BY-SA 4.0. Distributions that include the engine must also comply with its license. For bundled SpektraLab stock data, consult its provenance notice and each profile’s metadata. See “Tests and credits” above for the source photographs and their terms. [Engine license](https://github.com/andreavolpato/spektrafilm/blob/3bb2c2d2801ff68b92019cf1dbcbb133d60832bc/LICENSE) · [Profile and LUT license](https://github.com/andreavolpato/spektrafilm/blob/3bb2c2d2801ff68b92019cf1dbcbb133d60832bc/SPEKTRAFILM_LICENSE.txt) · [SpektraLab data notice](assets/stocks/NOTICE.md)
