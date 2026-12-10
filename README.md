# hx-multianim

[![Tests](https://github.com/bh213/hx-multianim/actions/workflows/tests.yml/badge.svg)](https://github.com/bh213/hx-multianim/actions/workflows/tests.yml)
[![Haxelib](https://img.shields.io/badge/haxelib-hx--multianim-orange)](https://lib.haxe.org/p/hx-multianim/)
[![License](https://img.shields.io/badge/license-BSD--3--Clause-blue)](LICENSE)

A Haxe library for creating animations and pixel art UI elements using the [Heaps](https://heaps.io/) framework. Define state animations and programmable UI components with a custom `.manim` DSL.

## Interactive Playground

Try it live: **[hx-multianim Playground](https://bh213.github.io/hx-multianim-playground/)**

Edit `.manim` files in the browser and see results instantly. Source: [hx-multianim-playground](https://github.com/bh213/hx-multianim-playground).

## Visual Test Report

Browse all rendered examples: **[Visual Test Report](https://bh213.github.io/hx-multianim/test-report/screenshots/index.html)**

90+ visual tests covering UI components, layouts, filters, particles, animated paths, and more. Tests run automatically on every push via GitHub Actions.

Tile maps against 3D renders of the same solids, on every grid: **[Tile Maps Report](https://bh213.github.io/hx-multianim/tile3d-report/index.html)**

## Documentation

- **[.manim Format Reference](docs/manim.md)** — UI elements, programmables, layouts, graphics, particles, and data blocks
- **[.manim Quick Reference](docs/manim-reference.md)** — Table-based lookup of all `.manim` elements, properties, and operations
- **[Animated Paths Guide](docs/animpaths.md)** — Paths, curves, easing, animated path traversal, projectiles, and examples
- **[Programmable Macros](docs/manim.md#programmable-macros-compile-time-code-generation)** — Compile-time code generation tutorial and reference
- **[Data Blocks](docs/manim.md#data)** — Static typed data definitions with macro codegen
- **[.anim Format Reference](docs/anim.md)** — State animations with playlists and extra points
- **[.anim Quick Reference](docs/anim-reference.md)** — Table-based lookup of all `.anim` declarations, filters, conditionals, and Haxe API

## Getting Started

### Prerequisites

#### Install Haxe
Download and install Haxe from [haxe.org](https://haxe.org/download/).

#### Install Lix (Recommended)
[Lix](https://www.npmjs.com/package/lix) is the modern package manager for Haxe projects:
```bash
npm install -g lix
```

### Quick Start

1. **Add to your project**:
   ```bash
   haxelib install hx-multianim
   # or with lix:
   lix install haxelib:hx-multianim
   ```
   ```hxml
   -lib hx-multianim
   -lib heaps
   ```
   > `-lib hx-multianim` automatically applies the library's `extraParams.hxml`, which registers the `.atlas2` resource extension. If you reference the sources directly via `-cp` instead, add `--macro bh.base.AtlasMacroInit.init()` to your hxml yourself.

2. **Create a UI element** (`.manim`):
   ```
   version: 1.0

   #textDemo programmable() {
     text(dd, "Hello World", red, left, 200): 0, 0
     text(m3x6, "Centered text", blue, center, 200): 0, 20
   }
   ```

3. **Load and build in Haxe**:
   ```haxe
   import bh.multianim.MultiAnimBuilder;

   // Load the .manim file
   var fileContent = byte.ByteData.ofString(sys.io.File.getContent("ui.manim"));
   var builder = MultiAnimBuilder.load(fileContent, resourceLoader, "ui.manim");

   // Build a programmable element
   var result = builder.buildWithParameters("textDemo", new Map());
   scene.addChild(result.object);
   ```

4. **Create a state animation** (`.anim`):
   ```
   sheet: characters
   states: direction(l, r)

   animation idle {
       fps: 4
       playlist {
           sheet: "player_${direction}_idle"
       }
   }
   ```

5. **Load and use AnimationSM**:
   ```haxe
   import bh.stateanim.AnimParser;
   import bh.stateanim.AnimationSM;

   // Load and parse
   var parsed = resourceLoader.loadAnimParser("character.anim");

   // Create state selector
   var stateSelector:AnimationStateSelector = ["direction" => "l"];

   // Create animation state machine
   var animSM = parsed.createAnimSM(stateSelector);
   scene.addChild(animSM);

   // Control animations
   animSM.play("idle");
   ```

## UIScreen System

The library provides a screen management system for building complete UI applications.

### ScreenManager

`ScreenManager` handles screen lifecycle, resource loading, and hot-reloading:

```haxe
import bh.ui.screens.ScreenManager;

class Main extends hxd.App {
    var screenManager:ScreenManager;

    override function init() {
        screenManager = new ScreenManager(this);
        screenManager.switchTo(new MainMenuScreen(screenManager));
    }

    override function update(dt:Float) {
        screenManager.update(dt);
    }
}
```

### UIScreen

Extend `UIScreenBase` to create screens with UI elements:

```haxe
import bh.ui.screens.UIScreen;
import bh.ui.screens.ScreenManager;

class MainMenuScreen extends UIScreenBase {
    var builder:MultiAnimBuilder;

    public function new(screenManager:ScreenManager) {
        super(screenManager);
    }

    public function load() {
        // Load .manim file with hot-reload support
        builder = screenManager.buildFromResourceName("ui/mainmenu.manim", true);

        // Build and add UI elements
        var panel = builder.buildWithParameters("mainPanel", []);
        addBuilderResult(panel);

        // Add interactive elements
        var button = addButton(builder.createElementBuilder("button"), "Start Game", null);
        addElementWithPos(button, 100, 200);
        button.onClick = () -> onStartGame();
    }

    public function onScreenEvent(event:UIScreenEvent, source:Null<UIElement>) {
        // Handle UI events
    }
}
```

### Layers

Screens support multiple z-order layers for proper element stacking:

```haxe
// Built-in layers (lowest to highest)
BackgroundLayer  // Layer index 1
DefaultLayer     // Layer index 3
ModalLayer       // Layer index 5

// Add elements to specific layers
addElement(button, ModalLayer);
addObjectToLayer(sprite, BackgroundLayer);
```

### UI Elements

`UIScreenBase` provides helper methods for common UI components. Settings are injected automatically via `MacroUtils.macroBuildWithParameters` or passed explicitly. See [docs/manim.md](docs/manim.md#ui-components) for full component reference.

```haxe
// Buttons
var btn = addButtonWithSingleBuilder(builder, "button", settings, "Click Me");
// or with explicit builder
var btn = addButton(builder.createElementBuilder("button"), "Click Me", settings);

// Checkboxes (buildName overridable via settings)
var cb = addCheckbox(builder, settings, true);

// Sliders (supports custom range via min/max/step settings)
var slider = addSlider(builder, settings, 50);
slider.min = 0;
slider.max = 1;
slider.step = 0.1;

// Progress bars (display-only, value 0-100)
var bar = addProgressBar(builder, settings, 75);

// Dropdowns (all sub-component names overridable via settings)
var dd = addDropdown(dropdownBuilder, panelBuilder, itemBuilder,
    scrollbarBuilder, "scrollbar", items, settings);

// Scrollable lists
var list = addScrollableList(panelBuilder, itemBuilder, scrollbarBuilder,
    "scrollbar", items, settings, 0, 200, 300);

// Radio buttons
var radio = addRadio(builder, settings, items, true, 0); // vertical, initially selected index 0
```

### Element Groups

Organize and manage related elements:

```haxe
// Create a group
createGroup("menuButtons");

// Add elements to group
addElementToGroup("menuButtons", button1);
addElementToGroup("menuButtons", button2);

// Remove all elements in group
removeGroupElements("menuButtons");
```

### Dialogs

Show modal dialogs over the current screen:

```haxe
// Show dialog
screenManager.modalDialog(new ConfirmDialog(screenManager), this, "confirm");

// Handle dialog result in onScreenEvent
public function onScreenEvent(event:UIScreenEvent, source:Null<UIElement>) {
    switch event {
        case UIOnControllerEvent(OnDialogResult(dialogName, result)):
            // Arrives after the dialog has closed: opening the next dialog here is fine
            if (dialogName == "confirm") {
                // Handle dialog result
            }
        default:
    }
}
```

## License

BSD 3-Clause — see [LICENSE](LICENSE) for details. Third-party assets and fonts are credited in [ATTRIBUTION.md](ATTRIBUTION.md).
