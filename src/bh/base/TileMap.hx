package bh.base;

import bh.base.TileGrid.TileGridKind;
import bh.multianim.BuilderError;
import bh.multianim.MultiAnimBuilder.BuilderResolvedSettings;
import bh.multianim.MultiAnimParser.AutotileFormat;
import bh.multianim.MultiAnimParser.ParsedSettingValue;
import bh.multianim.MultiAnimParser.ResolvedSettings;
import bh.multianim.MultiAnimParser.SettingValue;
import bh.multianim.MultiAnimParser.TilemapDef;
import bh.multianim.MultiAnimParser.TilemapLayerDef;
import bh.multianim.MultiAnimParser.TilemapLegendTools;
import bh.multianim.MultiAnimParser.TilemapMarkDef;
import bh.multianim.MultiAnimParser.TilemapRuleDef;
import bh.multianim.MultiAnimParser.TilesetCellDef;
import bh.multianim.MultiAnimParser.TilesetDef;
import bh.multianim.MultiAnimParser.TilesetRiseDef;
import bh.multianim.MultiAnimParser.TilesetRampDef;
import bh.multianim.MultiAnimParser.TilesetCutDef;
import bh.multianim.MultiAnimParser.TilesetBridgeDef;
import bh.multianim.MultiAnimParser.TileCollide;

/**
	What a tile map is drawn from, given by the builder that owns its tileset.
**/
typedef TileMapTiles = {
	/**
		The TileGroup of an autotile over a grid (`grid[y][x]`, non-zero is the terrain) whose `[0][0]`
		is the map's cell (`x0`, `y0`), drawn at every position or only those set in `where` (the
		autotile's own positions: corners for the corner format, cells otherwise; the same origin).
		Both may be sparse: empty rows, rows that stop short, a missing cell being 0; a map gives the
		grid of the cells around the chunks it draws and no more, so a chunk costs its own size
		wherever it is in the map.
	**/
	var autotile:(name:String, grid:Array<Array<Int>>, where:Null<Array<Array<Int>>>, x0:Int, y0:Int) -> h2d.TileGroup;

	/**
		The same over the isometric or hex grid a map's tileset says: each tile put on its cell (or
		corner) as the grid puts a frame (`TileGrid.frameX`). A map off the square grid uses this.
	**/
	var ?autotileOn:(name:String, grid:Array<Array<Int>>, where:Null<Array<Array<Int>>>, x0:Int, y0:Int, on:TileGrid) -> h2d.TileGroup;

	/**
		The tile an autotile draws for an index at map cell (x, y) (the one of several its position
		picks), flipped and half turned (`rot180`) in its frame as its mapping says, a quarter turn not
		in it (`autotileTurn`), with the size of the frame it was cut from; null where it draws nothing.
		A map off the square grid draws its ground tile by tile with it, back to front, and lifted
		autotiles (a level's edge, a platform's top) on its raised cells; any map, its cells and corners
		drawn by an autotile.
	**/
	var ?autotileTile:(name:String, index:Int, x:Int, y:Int) -> Null<MapFrame>;

	/**
		The quarter turn clockwise (1 or 3; 0 none) the piece `autotileTile` gives for the same index
		and cell is drawn with, its frame square. Taken as 0 when not given.
	**/
	var ?autotileTurn:(name:String, index:Int, x:Int, y:Int) -> Int;

	/**
		Whether an autotile turns any piece a quarter (`rot90`, `rot270`), which a map off the square
		grid cannot draw (`tilemap_grid`). Taken as false when not given.
	**/
	var ?autotileTurnsAQuarter:(name:String) -> Bool;

	/** An autotile's format, which says what its positions are; throws for a name the file has not. **/
	var autotileFormat:(name:String) -> AutotileFormat;

	/** An autotile's shapes by piece (`collide { }`), or null when it has none. **/
	var ?autotileCollide:(name:String) -> Null<Map<Int, TileCollide>>;

	/**
		Whether an autotile has a piece of its own for an index, false where another's stands in for it
		(`allowPartialMapping`): what `TileMap.artGaps` reports as a missing piece. Taken as true when not given.
	**/
	var ?autotileHasPiece:(name:String, index:Int) -> Bool;

	/** The frames of a name in a sheet, each placed in its untrimmed frame (`TileMap.frameOf`), or null when the sheet has no such name. **/
	var frames:(sheet:String, name:String) -> Null<Array<MapFrame>>;

	/**
		The frames of a name in a layer's own sheet (`sheet:` in the layer), found from the file that
		writes the map, where the tileset's atlas is found from the tileset's; `frames` when not given.
	**/
	var ?layerFrames:(sheet:String, name:String) -> Null<Array<MapFrame>>;

	/** A terrain's, a rise's or a cell's metadata, resolved as settings are; null when it has none. **/
	var metadata:(parsed:Map<String, ParsedSettingValue>) -> ResolvedSettings;
}

/**
	A frame a map puts on a cell: its tile, drawn from (`tile.dx`, `tile.dy`) of the frame it was cut
	from, and that frame's size. A packer that trims an atlas's frames to their pixels (`offset:` and
	`orig:`, as TexturePacker writes them) leaves a tile smaller than its frame: placed so, it is drawn
	where the whole frame would be, and stands on its cell by the whole frame's size off the square grid.
	`TileMap.frameOf` makes one of an atlas frame, `TileMap.tileFrame` of a tile drawn whole.
**/
typedef MapFrame = {
	final tile:h2d.Tile;
	final width:Int;
	final height:Int;
}

/** A rectangle of cells, `x1` and `y1` one past the last. **/
private typedef CellRect = {x0:Int, y0:Int, x1:Int, y1:Int};

/** A rectangle of the map's pixels, as `cull` is given one. **/
private typedef PixelRect = {x:Float, y:Float, w:Float, h:Float};

/**
	What a layer has at a cell, as `objectAt` says it: the cell's name, the anchor cell the layer's
	character is at, and the cells it covers (`x`, `y` its top-left, `width` by `height`; one by
	one for a cell of one).
**/
typedef TilemapObject = {
	final name:String;
	final anchorX:Int;
	final anchorY:Int;
	final x:Int;
	final y:Int;
	final width:Int;
	final height:Int;
	/** How its legend (or its rule) turns it, as written: `flipX`, `flipX rot90`; "" for none. **/
	final turn:String;
}

/**
	How a cell collides (`TileMap.collisionAt`): the shape a tileset's `collide:` gives it, its outline,
	and what gave it.
**/
typedef TilemapCollision = {
	/** `full`, `half`, `slope`, `oneway` or `poly`. **/
	final shape:String;
	/** A `half`'s or a `oneway`'s side (`top`, `right`, `bottom`, `left`), a `slope`'s corner (`nw`, `ne`, `se`, `sw`); null otherwise. **/
	final side:Null<String>;
	/**
		Its outline in the map's pixels, x, y in turn; empty off the square grid. A `oneway`'s is its
		cell from its surface to the far side: the edge on its `side` is the surface a game stands on
		(the cell's own edge, or set in from it by the inset, `oneway top 6`).
	**/
	final points:Array<Float>;
	/** What gave it: `terrain water`, `autotile shore 12` (a piece by its index), `rise 1`, `ramp stairs`, `bridge planks`, `cell tree`. **/
	final from:String;
}

/** A cut corner's piece on a cell (`TileMap.cutAt`): the cut's name, the corner it cuts, and which of the corner's pieces the cell draws. **/
typedef TilemapCut = {
	var name:String;
	/** `nw`, `ne`, `sw` or `se`: the corner of the level cut across. **/
	var corner:String;
	/** The cell's piece among the corner's, left to right from 0; `run` of them (1 for 45°, 2 for 2:1). **/
	var along:Int;
	var run:Int;
	/** The corner cell, the one the levels legend marks. **/
	var x:Int;
	var y:Int;
}

/** A ramp over a cell (`TileMap.rampAt`): its name, the levels it joins, the way down, and its own cell. **/
typedef TilemapRamp = {
	final name:String;
	/** The level of the ramp's own cell, at its foot. **/
	final low:Int;
	/** The level of the higher cell it climbs to. **/
	final high:Int;
	/** The direction of the side it stands in for, from the higher cell: the way down the ramp. **/
	final toward:String;
	/** The ramp's own cell, the first beyond the higher cell. **/
	final x:Int;
	final y:Int;
}

/**
	A bridge over a cell (`TileMap.bridgeAt`): its name, the level of its deck and of the ground under
	it, the way it runs, and its first and last cell along that way (x for `ew`, y for `ns`): the
	ground it stands on is just past them.
**/
typedef TilemapBridge = {
	final name:String;
	/** The level of its deck: of the ground past both its ends. **/
	final deck:Int;
	/** The level of the cell's own ground, under the deck. **/
	final ground:Int;
	/** `ew` (running east-west) or `ns` (north-south). **/
	final runs:String;
	final from:Int;
	final to:Int;
}

/**
	A cell where the tileset has no art for what the map asks (`TileMap.artGaps`), so it is drawn
	with less or with another piece:
	- `edge`: a raised level's rim whose terrain has no edge, where the tileset outlines others
	  (`edge:`, `edge <terrain>:`): its outline is not drawn;
	- `side`: a drop the tileset draws sides for (a rise facing that way), with no rise for this
	  terrain or this many levels: its side is not drawn;
	- `piece`: an autotile's piece the cells around ask for (a level's edge, or the cell's terrain)
	  that the autotile has not: a cross set's pattern of its 13 has none for (a ledge one cell wide,
	  an edge with a notch on its far side, a cell alone), or an index `allowPartialMapping` draws
	  another's tile for.
**/
typedef TilemapArtGap = {
	final x:Int;
	final y:Int;
	/** `edge`, `side` or `piece`. **/
	final kind:String;
	/** The terrain the cell is drawn as (`drawnTerrainAt`), null for none. **/
	final terrain:Null<String>;
	/** The level whose edge or side it is (an edge's, a side's top); the cell's own for a terrain's piece. **/
	final level:Int;
	/** A side's direction (`down`, …), null for the others. **/
	final toward:Null<String>;
	/** The autotile of a missing piece, null for the others. **/
	final autotile:Null<String>;
	/** The index the cells ask that autotile for (-1 for the others); for a cross set's pattern with no piece, the one drawn in its place. **/
	final index:Int;
	final message:String;
}

/**
	A character of a layer's legend, resolved once as the rows are read, so a cell drawn costs no
	lookup: what it draws, where about its cell (`draw`, the anchor of an object of several cells),
	its tileset cell and that cell's metadata.
**/
private typedef LayerEntry = {
	final name:String;
	final frames:Array<MapFrame>;
	final draw:String;
	final anchorX:Int;
	final anchorY:Int;
	final cell:Null<TilesetCellDef>;
	final metadata:ResolvedSettings;
	/** Pixels its picture is moved past the tileset's offset (the cell's `offset:`). **/
	final offsetX:Int;
	final offsetY:Int;
	/** The clock its frames play by (`fps:` on its cell), an index into the map's clocks; -1: its frames are variants by position. **/
	final clock:Int;
	/** The ground terrain its cells count as for the autotiles around them (`countsAs:` on its cell), by index; -1 for none. **/
	final countsAs:Int;
	/** The connect16 autotile it is drawn by (`autotile:` on its cell), its piece picked by the same cell beside it; null: by its frames. Its `frames` are then every piece, for how far it reaches. **/
	final autotile:Null<String>;
	/** Its turn as the legend or a rule writes it (`Autotile.transform`'s bits), 0 for none. **/
	final turn:Int;
	/** Quarter turns clockwise it is drawn with: 0, 1 or 3. Its flips (and a half turn, both of them) are in its frames. **/
	final turns:Int;
	/** Its cell's shape (`collide:`), turned as it is; null for none. An object of several cells' is in its whole footprint's box. **/
	final collide:Null<TileCollide>;
	/** Its autotile's shapes by piece (`collide { }` in a connect16 autotile it is drawn by), over `collide`; null for none. **/
	final pieces:Null<Map<Int, TileCollide>>;
}

/** Terrains a rule names, by index: grounds, and overlays as their bits; `none`: a cell with no ground and no overlay, and what is outside the map. **/
private typedef RuleTerrains = {
	final grounds:Array<Bool>;
	final overlays:Int;
	final none:Bool;
}

/** A rule's test of the one neighbour at (cx + dx, cy + dy): it has one of the terrains, or with `not` none of them. **/
private typedef RuleToward = {
	final dx:Int;
	final dy:Int;
	final not:Bool;
	final terrains:RuleTerrains;
}

/** A layer's `rule { }`, its names read against the tileset and the layer's entries. **/
private typedef RulePlan = {
	final on:RuleTerrains;
	final beside:Null<RuleTerrains>;
	final notBeside:Null<RuleTerrains>;
	/** `above:`, `below:`, `left:`, `right:` and their `not` forms; null when the rule has none. **/
	final toward:Null<Array<RuleToward>>;
	final levelMin:Int;
	final levelMax:Int;
	final chance:Float;
	/** The layer entries it places, and the running sums of their weights. **/
	final entries:Array<Int>;
	final sums:Array<Float>;
}

/**
	A terrain as the ground off the square grid draws it, in a chunk: its frames, or its autotiles (one,
	or one an animation frame) with its mask, where it draws and its transitions (an autotile a frame
	each too).
**/
private typedef GroundPlan = {
	final terrain:Int;
	final frames:Null<Array<MapFrame>>;
	final autotiles:Array<String>;
	final format:AutotileFormat;
	final mask:Null<Array<Array<Int>>>;
	final where:Null<Array<Array<Int>>>;
	final transitions:Array<GroundTransition>;
}

/**
	A transition as the ground off the square grid draws it: its autotiles (one a frame), where it
	draws, and the mask they are indexed over (the terrain's own, its ignored terrains' cells added).
**/
private typedef GroundTransition = {
	final autotiles:Array<String>;
	final format:AutotileFormat;
	final where:Array<Array<Int>>;
	final mask:Array<Array<Int>>;
	/** The mask starts a position up and left of the pass (`ignore: none`, `transitionMask`). **/
	final ringed:Bool;
}

/**
	A clock an animation is shown by, shared by every chunk: the time into its frame, the frame shown,
	how many frames, and seconds a frame.
**/
private typedef AnimClock = {
	var time:Float;
	var index:Int;
	final frames:Int;
	final seconds:Float;
}

/** The step from a cell to its neighbour toward a side, as `TileMap.towardStep` says it. **/
typedef TowardStep = {
	final dx:Int;
	final dy:Int;
}

/** A chunk's part of the ground pass for one row, or half row (`Chunk.halfRows`): its place among every chunk's is `key`. **/
private class HalfRowPart extends h2d.Object {
	public final key:Int;

	public function new(key:Int) {
		super();
		this.key = key;
	}
}

/**
	A square of the map drawn on its own, so a change is drawn again where it is and only that, and
	what is off screen is not drawn at all. What it draws is in its parts of the map's passes.
**/
private class Chunk {
	public final rect:CellRect;
	/** Its part of each of the map's passes, by the pass's index: null until it draws there. **/
	public final parts:Array<Null<h2d.Object>>;
	/** Objects of several cells anchored in this chunk, among the actors. **/
	public var objects:Array<h2d.Object> = [];
	/** An animation's frames in this chunk, by its clock (`terrain`: a terrain's index, or past the terrains a cell's clock). **/
	public var animated:Array<{terrain:Int, frames:Array<h2d.Object>}> = [];
	/** Its tiles are to be drawn again. **/
	public var dirty = true;
	/** Its cells' sides and metadata are as the rows are now; worked out without drawing when asked. **/
	public var resolved = false;
	/** In view, after culling: its parts and objects are shown. **/
	public var shown = true;
	/** The culling that last found it in view (`TileMap.cullStamp`). **/
	public var stamp = 0;

	/** Its place in the map's chunks, row by row: the order its parts keep in a pass off the square grid. **/
	public var index = 0;

	/**
		On a lifted hex map, its part of the ground pass a row each (a half row on flat hexes,
		`TileMap.halfRowPart`), kept among every chunk's by row then chunk column: a raised cell's side
		reaches into the cells behind it, which may be in the chunk beside it, on either side (on pointy
		hexes the row behind is shoved half a cell), so a chunk drawn whole before or after the next one
		would cover it or leave it uncovered.
	**/
	public var halfRows:Array<HalfRowPart> = [];

	public function new(rect:CellRect, passes:Int) {
		this.rect = rect;
		parts = [for (_ in 0...passes) null];
	}
}

/**
	A tile map (`#name tilemap { … }` in a .manim), drawn from its tileset:

	- the terrains, bottom first, each drawn under every terrain after it (an autotile over the
	  cells of that terrain and of the terrains after it, or the variants of an atlas name), and where
	  two meet, the pair's `transition` autotile over the upper one's own (the terrains it says
	  `ignore:` of counting as the upper one);
	- the overlays (`over: true`), after the ground terrains, in the tileset's order: each over its
	  own cells alone (the legend's `"=": water + boardwalk`), its autotile reading those cells and
	  the ones of the overlays it `joins`; nothing is drawn under one but its cell's ground;
	- the levels: each outlined with the tileset's `edge` (the one of the terrain on top, where the
	  tileset has one for it), along its rim only, and beyond a higher cell, toward the lower
	  neighbour its rise faces (`toward:`, down by default), the rise's `side` over `span` cells. On the square grid nothing is lifted (off it, see the grid docs: a raised cell is): what
	  stands on a higher level stands on its cells, where they are drawn;
	- the platforms (a tree top, a roof: a kind of higher level that is not the ground raised, where the
	  map's levels legend says one): each drawn with its own `edge` over all of it, and its own sides;
	- the cell layers, each from its own sheet (the tileset's atlas by default), drawn `under` the
	  actors, `over` them, or at the `top`, above everything; a `cell` of the tileset may say otherwise,
	  and a cell with a `size` is an object of several cells, drawn among the actors by default, whose
	  name and metadata every cell it covers has (`cellAt`, `objectAt`, `metadataAt`). A cell drawn
	  `side` is in place of a rise's side: where it covers one, the side's pieces are not drawn and it
	  is drawn in their place and order (a doorway, an arch or a drain in a wall face), the run of the
	  side going on past it as if whole; on the square grid in the sides' pass, after them, as any
	  layer cell is placed; on a lifted map a piece a level, as the raised cell's side is (`emitSideCells`);
	- the decor and the actors in one layer, `actors`, sorted by their feet (`y`) every frame; on the
	  square grid a terrain drawn `sorted` stands there too, a row of a chunk's tiles one object sorted
	  by the bottom of its cells (`drawSortedTerrain`), and so do the bridges, at the bottom of all
	  each draws (`drawBridges`); an actor given a level (`setActorLevel`) is drawn on a bridge's deck.

	The tileset's `tileOffset` moves every frame on every grid; what stands among the actors still
	sorts by its cells.

	The map is drawn in chunks of `chunkSize` cells a side (`TileMap.defaultChunkSize`, 32), each as
	it is first in view and again when a cell of it (or, at its border, of a neighbour) changes, so a
	change costs its chunk and a big map costs what is seen of it. The view is `cull(x, y, w, h)` (the
	part of the map in view, in its own pixels), or by itself the scene's size when the map is in a
	scene and `cullToScene` is on (the default; a game with a camera calls `cull`, since a camera is
	not in an object's place); a map in no scene and given no view is drawn whole.

	It steps itself as it is drawn: the animated terrains and the sorting run in `sync`, with the frame's
	time, so nothing is to be called from the game loop. `sortActors = false` turns the sorting off.

	What a cell means to the game is its metadata, from the tileset: its terrain's, its overlays', a
	rise's side over it, then each layer's cell there (an object's, over every cell it covers), a later one winning,
	read as settings are (`metadataAt(x, y).getBoolOrDefault("wall", false)`). The map says what is
	where (`terrainAt`, `levelAt`, `cellAt`, `objectAt`, `sideAt`, `mark`) and may be changed while
	the game runs (`setTerrain`, `setLevel`, `setCell`): however many cells change, the chunks they
	are in are drawn again once, as they are next in view; `redraw()` draws it all now. Reading a
	cell draws nothing: `terrainAt`, `levelAt` and `cellAt` read the rows, and `sideAt` and
	`metadataAt` work out a changed chunk's sides and metadata by themselves, so a game that reads
	the whole map (pathfinding) does not draw the whole map.
**/
class TileMap extends h2d.Object {
	/** Every tile map in a scene: what the DevBridge's `map_list` and `map_get` read, and hot reload redraws. **/
	public static final showing:Array<TileMap> = [];

	/** Cells a side of a chunk, for maps made from now on; `chunkSize` is a map's own. **/
	public static var defaultChunkSize = 32;

	/** How its tiles are sampled: true Linear, false Nearest, null as each atlas page or the scene
	 *  says (`smooth:` on its element). Every chunk drawn, now and as each is drawn later. **/
	public var smooth(default, set):Null<Bool> = null;

	function set_smooth(v:Null<Bool>):Null<Bool> {
		smooth = v;
		// null too: the drawn chunks say nothing again, drawn as their page or the scene says
		for (c in chunks)
			smoothChunk(c, v);
		return v;
	}

	static function smoothChunk(c:Chunk, v:Null<Bool>):Void {
		for (p in c.parts)
			if (p != null)
				smoothTree(p, v);
		for (p in c.halfRows)
			smoothTree(p, v);
		for (o in c.objects)
			smoothTree(o, v);
	}

	static function smoothTree(o:h2d.Object, v:Null<Bool>):Void {
		if (Std.isOfType(o, h2d.Drawable))
			(cast o : h2d.Drawable).smooth = v;
		for (child in o)
			smoothTree(child, v);
	}

	/** The map's name in its file. **/
	public final mapName:String;

	/** The .manim file it was read from. **/
	public var sourceName(default, null):String;

	/** A cell's width in pixels: the grid's `tileWidth` (the square's side on a square grid). **/
	public var tileSize(default, null):Int = 0;

	/** The grid the tileset lays its tiles on (`grid:`): where every cell is on screen, and its neighbours. **/
	public var grid(default, null):TileGrid;

	/**
		Pixels a level raises a cell, drawn lifted: on the isometric and hex grids the tileset's
		`lift:`, half a cell's height when unsaid; 0 on the square grid, where nothing is lifted.
	**/
	public var lift(default, null):Float = 0;

	public var width(default, null):Int = 0;
	public var height(default, null):Int = 0;

	/**
		The tileset's `levelBlock: w, h` (1 and 1 without one): levels are whole blocks of that many
		cells, the blocks on multiples of it from the map's top left; `setLevel` changes the block a
		cell is in.
	**/
	public var levelBlockW(default, null):Int = 1;
	public var levelBlockH(default, null):Int = 1;

	/**
		Whether the cells where the tileset has no art for what the map asks are marked on the map: a
		magenta frame over each of `artGaps()`, kept up to date as the map changes. Off by default;
		for a game's editor or a debug key.
	**/
	public var showArtGaps(default, set):Bool = false;

	// The marks `showArtGaps` draws, and the rows' version they were drawn at
	var gapOverlay:Null<h2d.Graphics> = null;
	var gapOverlayVersion = -1;

	function set_showArtGaps(v:Bool):Bool {
		showArtGaps = v;
		if (!v && gapOverlay != null) {
			gapOverlay.remove();
			gapOverlay = null;
		}
		gapOverlayVersion = -1;
		return v;
	}

	/** Cells a side of a chunk: what is drawn again when a cell changes, and what culling keeps or drops. `setChunkSize` changes it. **/
	public var chunkSize(default, null):Int;

	public var chunkCols(default, null):Int = 0;
	public var chunkRows(default, null):Int = 0;

	/** The map as it is now: the parsed definition's rows, changed by `setTerrain`, `setLevel` and `setCell`. Read it; change it through them. **/
	public var def(default, null):TilemapDef;

	/** The parse's definition the map was last read from, as the builder's `refreshTilemap` tells a map it has read already. **/
	public var sourceDef(default, null):TilemapDef;

	public var tileset(default, null):TilesetDef;

	/** A `tilemap(fill(…))`'s: the builder that last made it, from whose tileset it is made again
		(a hot reload makes it again from the reloaded file's; a refill asked of the old builder,
		which a result or codegen factory still holds, goes to this one). **/
	@:allow(bh.multianim.MultiAnimBuilder)
	var filledBy:Null<bh.multianim.MultiAnimBuilder> = null;

	/** Decor and actors, sorted by their feet (`y`) every frame unless `sortActors` is off. Add an actor with `addActor`. **/
	public final actors:h2d.Layers;

	/**
		Whether `actors` are sorted by their feet every frame (the default). Off, they keep the order
		they were added in, or the one the game gives them: a map with no actors that move, or a game
		that sorts its own.
	**/
	public var sortActors:Bool = true;

	// The level each actor the game gave one stands on (`setActorLevel`), for the bridges; the keys
	// the actors are sorted by while any has one, reused; a scratch cell for an actor's feet
	var actorLevels:Map<h2d.Object, Int> = new Map();
	var actorLevelCount = 0;
	var sortKeys:Array<Float> = [];
	final feetCell = new h2d.col.IPoint();

	/**
		Whether chunks out of the scene's view are left undrawn, the view being the scene's size seen
		through the map's own place and scale (the default). A game with a camera, which is not in an
		object's place, says the view itself with `cull`; a map not in a scene is drawn whole.
	**/
	public var cullToScene:Bool = true;

	var tiles:TileMapTiles;
	final ground:h2d.Object;
	final overLayer:h2d.Object;
	final topLayer:h2d.Object;
	// The map's draw order, one object a pass: each terrain bottom first, the levels' edges and the
	// platforms' tops, the sides, then each layer's cells under the actors (in `ground`); each
	// layer's cells over them (in `overLayer`) and at the top (in `topLayer`). A chunk draws into
	// its own part of each pass, so what it draws past its cells (a corner autotile's tile half a
	// cell up and left of its corner, an object reaching into the next chunk) is under every later
	// pass of every chunk and over every earlier one, as the map drawn in one piece is.
	var passes:Array<h2d.Object> = [];
	// on a lifted hex map, the ground pass's one child: every chunk's half rows (`Chunk.halfRows`), by key
	var halfRowHolder:Null<h2d.Object> = null;
	var edgePass = 0;
	var sidePass = 0;
	var underPass = 0;
	var overPass = 0;
	var topPass = 0;
	var chunks:Array<Chunk> = [];
	var decor:Array<h2d.Object> = [];
	// The chunk being drawn, off the square grid: its terrains' plans, and its raised cells' columns
	// by cell index (what `drawLayers` puts a raised cell's layer cells into)
	var chunkPlans:Array<GroundPlan> = [];
	var columnOf:Map<Int, ColumnTiles> = [];
	// The clocks of the animations, shared by every chunk: one a terrain (by its index, its frames its
	// autotiles), then one for each cell that plays its frames (`fps:`), by cell and frame count, which
	// every layer placing it shares
	var animClocks:Array<AnimClock> = [];
	// Per cell, kept as the rows are and read without a draw: its terrain's index in the tileset
	// (-1 for none), its level (0 without levels), and its platform's index in `platformNames` (-1
	// for the ground); the rows are strings, and a character read from one is a string made
	var terrainIndex:Array<Int> = [];
	// Per cell: the ground terrain its row says (-1 for none), which `terrainIndex` is but on a raised
	// level's rim, where a terrain with `rim:` is drawn as that one (`rimGround`); per terrain the
	// index of its `rim:` terrain, -1 for none; and whether any terrain has one
	var writtenGround:Array<Int> = [];
	var rimGround:Array<Int> = [];
	var anyRim = false;
	// Per cell, kept as `terrainIndex` is: the overlays on it, one bit an overlay (`overlayBitOf`), and
	// which of the legend's sets of overlays that is (`overlayComboBits`, 0 for none), for its metadata
	var overlayBits:Array<Int> = [];
	var overlayCombo:Array<Int> = [];
	var overlayComboBits:Array<Int> = [];
	// Per terrain of the tileset: its bit if it is an overlay (`over: true`), 0 for a ground terrain;
	// and the bits its autotile counts as its own, its own and those it `joins`
	var overlayBitOf:Array<Int> = [];
	var joinBitsOf:Array<Int> = [];
	// Per terrain of the tileset: the grounds its line's end opens into (`mouth:`), by index; empty for none
	var mouthTerrains:Array<Array<Int>> = [];
	// Per character of the terrain legend: the ground's index (-1 for none) and the set of overlays
	var legendGround:Map<String, Int> = [];
	var legendOverlays:Map<String, Int> = [];
	// Per cell: the highest terrain a layer cell over it counts as (`countsAs:`), -1 for none; and whether any
	// layer's legend has a cell that joins, so a map without one is read and drawn as it always was
	var joinedIndex:Array<Int> = [];
	var anyJoins = false;
	var levelIndex:Array<Int> = [];
	var platformIndex:Array<Int> = [];
	// The tileset's ramps, and per cell the one its levels character stands for (-1 for none)
	var rampDefs:Array<TilesetRampDef> = [];
	var rampIndex:Array<Int> = [];
	// Whether a ramp has a `top:` to draw on the higher cells it hangs from (`drawRampTops`)
	var rampTops = false;
	// a ramp draws over the level's cells around its top (`topOuterLeft:` … `topBesideRight:`)
	var rampTopOverlays = false;
	// the overlays of one cell, filled and read in one loop step of `drawRampTops` (nothing it calls
	// fills it again): not kept, not shared with another caller
	final rampOverlayNames:Array<String> = [];
	// Per cell, worked out with the sides (`scanRises`), as `sides` is: the ramp drawn over it (-1 for
	// none), and for it the higher cell's level, the side's direction (by its index in `towardNames`)
	// and the ramp's own cell, the first beyond the higher cell
	var rampCover:Array<Int> = [];
	var rampHigh:Array<Int> = [];
	var rampToward:Array<Int> = [];
	var rampFrom:Array<Int> = [];
	// The tileset's cut corners, and per cell the one its levels character stands for (-1 for none)
	var cutDefs:Array<TilesetCutDef> = [];
	var cutIndex:Array<Int> = [];
	// The tileset's bridges, and per cell the one its levels character stands for (-1 for none); per
	// cell of a bridge that stands (`readBridges`), its deck's level, the way it runs (0 east-west, 1
	// north-south) and its first and last cell along that way, -1 elsewhere; the longest `span:`
	var bridgeDefs:Array<TilesetBridgeDef> = [];
	var bridgeIndex:Array<Int> = [];
	var bridgeDeck:Array<Int> = [];
	var bridgeDir:Array<Int> = [];
	var bridgeFrom:Array<Int> = [];
	var bridgeTo:Array<Int> = [];
	var bridgeSpan = 0;
	// The platforms the map's levels legend names, each once
	var platformNames:Array<String> = [];
	// Per layer (as `def.layers`): its legend resolved, each character an entry, and per cell the
	// entry whose character is there (-1 elsewhere) and the index (`cy * width + cx`) of the cell
	// whose character covers it - its own for a cell of one, the anchor's for an object - or -1
	var layerEntries:Array<Array<LayerEntry>> = [];
	var layerEntryOf:Array<Map<String, Int>> = [];
	var layerCell:Array<Array<Int>> = [];
	var covers:Array<Array<Int>> = [];
	// Per layer: for a layer on corners (`on: corners`), per corner (`y * (width + 1) + x`) the entry whose
	// character is there, -1 elsewhere; its `layerCell` and `covers` are empty (-1), as it covers no cell.
	// Null for a layer on cells
	var cornerCell:Array<Null<Array<Int>>> = [];
	// Per layer with rules (`rule { }`), else null: its rules; and per cell whether the layer's cell
	// there is the map's own (written in its rows, or set by `setCell`, a space too), which no rule
	// changes; and how far a change of terrain or level reaches the rules' cells (the largest object
	// they place, and its neighbours)
	var layerRules:Array<Null<Array<RulePlan>>> = [];
	var layerOwn:Array<Null<Array<Bool>>> = [];
	var ruleReach = 0;
	// Some layer's legend has a cell drawn in place of a rise's side (`draw: side`): only then does a
	// side drawn look at the layers over it, so a map without one draws its sides as it always did
	var hasSideCells = false;
	// Per cell: the rise of a side drawn over it, 0 for none; and which of the tileset's rises drew it, -1 for none
	var sides:Array<Int> = [];
	var sideRises:Array<Int> = [];
	// Per cell: the piece of its rise's side it is (`RISE_PIECES`), where the rise has shapes by piece; -1 else
	var sideRole:Array<Int> = [];
	// The tileset's metadata, resolved once a source: per terrain and per rise (as tileset.rises);
	// a cell's is in its layer entries
	var terrainMetadata:Array<ResolvedSettings> = [];
	var riseMetadata:Array<ResolvedSettings> = [];
	// Per cell: its metadata, merged; one object a combination of sources, shared by every cell of
	// it: a terrain's own where nothing else is on the cell, else in `mergedSettings` by the combination
	var metadata:Array<BuilderResolvedSettings> = [];
	var terrainSettings:Array<BuilderResolvedSettings> = [];
	// Collision (`collide:`): each terrain's own shape, and its autotile's by piece with the autotile's
	// format; each rise's, ramp's and bridge's as `riseMetadata` is indexed
	var terrainCollide:Array<Null<TileCollide>> = [];
	var pieceCollide:Array<Null<Map<Int, TileCollide>>> = [];
	var pieceFormat:Array<Null<AutotileFormat>> = [];
	var riseCollide:Array<Null<TileCollide>> = [];
	// each rise's shapes by the piece its side draws on a cell (`collide { left: … }`), as `tileset.rises`
	var risePieceCollide:Array<Null<Map<String, TileCollide>>> = [];
	var anyRiseCollide = false;
	// whether a layer on corners has a cell with a shape (`solidAt` looks at corners then)
	var anyCornerCollide = false;
	// the box `shapeAt`'s or `cornerShapeAt`'s shape is in, in the map's pixels: its cell, an object's
	// whole footprint, a corner's cell-sized square
	var shapeBoxX = 0.0;
	var shapeBoxY = 0.0;
	var shapeBoxW = 0.0;
	var shapeBoxH = 0.0;
	// a layer cell's anchor, or a corner's index, for an autotile piece's shape (`shapeFrom`)
	var shapeAux = -1;
	// a cut's slant through a cell, as `cutSlantOf` found it: its corner (0 nw … 3 se), the cut, its
	// first column's left in pixels, its run in cells, the row of the cut's cell, how far its face reaches
	// down (pixels), whether the cell is the cut's own; and the level a cut-off top shows (`cutRegion`)
	var slantCorner = -1;
	var slantCut = -1;
	var slantLeft = 0.0;
	var slantRun = 1;
	var slantRow = 0;
	var slantBand = 0.0;
	var cutLow = 0;
	// the cell under a bottom corner's cut whose rise draws its face, -1 for none
	var slantFace = -1;
	// what `shapeAt` last found its shape on: 0 a terrain, 1 a terrain's autotile piece, 2 a rise, ramp
	// or bridge, 3 a layer's cell (-1 none); the terrain, rise or layer, and the piece's index or the anchor
	var shapeKind = -1;
	var shapeSource = -1;
	var shapePiece = -1;
	// `shapeFrom`'s strings, by `shapeKind` then by what gave the shape (`shapeFromKey`): one made
	// for each, emptied by `setSource`
	final fromCache:Array<Null<haxe.ds.IntMap<String>>> = [for (_ in 0...8) null];
	// `cutWallOutline`'s cell square and its first clip, the same arrays every call
	final clipSquare:Array<Float> = [for (_ in 0...8) 0.0];
	final clipHalf:Array<Float> = [];
	// the longest `span` of the tileset's rises (`maxSpan`), from `setSource`
	var riseSpan = 0;
	// each rise's ends and wedges, every piece in reading order (empty: none), as `tileset.rises`; whether
	// its cells are numbered along their run (a middle of several, a left end of several); the most
	// pieces any end or wedge has (how far along a run one cell's piece or wedge reaches)
	var riseLefts:Array<Array<String>> = [];
	var riseRights:Array<Array<String>> = [];
	var riseOuterLefts:Array<Array<String>> = [];
	var riseOuterRights:Array<Array<String>> = [];
	var riseNumbered:Array<Bool> = [];
	var riseEnds = 1;
	// the cells around one an autotile's piece is worked out from, for its shape
	final pieceMask:Array<Array<Int>> = [[0, 0, 0], [0, 0, 0], [0, 0, 0]];
	// A combination's key: its sources' indices in a mixed radix (terrain, rise, each layer's
	// entry, each one more than its count, none 0), an Int while the combinations fit in one;
	// a string otherwise, in `mergedSettings`
	var mergedByKey:Map<Int, BuilderResolvedSettings> = [];
	var mergedSettings:Map<String, BuilderResolvedSettings> = [];
	var intMetadataKeys = true;
	// The frames of a terrain's `cells:`, and of a rise's side pieces as they are first drawn, once a source
	var terrainFrames:Array<Null<Array<MapFrame>>> = [];
	// A terrain's `offset:`, pixels its tiles and its transitions' are moved past the tileset's tileOffset
	var terrainOffsetX:Array<Int> = [];
	var terrainOffsetY:Array<Int> = [];
	var pieceFrames:Map<String, Array<MapFrame>> = [];
	// The edge autotiles a level is outlined with: the tileset's own, then each terrain's
	var edgeNames:Array<String> = [];
	// Per transition (as `tileset.transitions`), once a source: the index of the terrain it is drawn
	// toward (-1 for none), and by terrain index whether it counts as the transition's own (`ignore:`),
	// after them whether `none` does (the map's edge and its cells of no terrain), null for a
	// transition with no `ignore:`
	var transitionFrom:Array<Int> = [];
	var transitionIgnored:Array<Null<Array<Bool>>> = [];
	// How many cells past its anchor's an object of a layer draws (its footprint and its image),
	// the most of any; the view reaches that far past a chunk too, so an object is drawn and
	// shown as soon as any of it is in view, though only its anchor's chunk draws it
	var objectReach = 0;
	var cullMargin = 0;
	// The tileset's rises, worked out once a source: the sides they face (`toward:`, each once),
	// and which rise a cell takes, by side, terrain, platform and levels (`riseFor`'s answer)
	var towardNames:Array<String> = [];
	var riseTable:Array<Int> = [];
	var riseLevels = 0;
	// Where a side's run starts, per side faced and line of cells along it (`runStride` lines a
	// side): the run's rise, its first and the last cell seen, along the line. A chunk starting
	// in a run reads its start here, found by the chunk before it, instead of walking back; good
	// while `rowsVersion` (bumped by every change) is the one it was written at
	var runStride = 0;
	var runVersion:Array<Int> = [];
	var runIndex:Array<Int> = [];
	var runStart:Array<Int> = [];
	var runEnd:Array<Int> = [];
	var rowsVersion = 0;
	// A scan's wedges past a run's end (`outerLeft`/`outerRight`), drawn once every side is, where
	// none is: WEDGE_FIELDS ints each (the cell beside the end, the side's step, the top's level, the
	// rise, which end, the levels), `wedgeCount` of them; kept between scans, written over
	var wedges:Array<Int> = [];
	var wedgeCount = 0;
	static inline final WEDGE_FIELDS = 8;
	// Some chunk is dirty: drawn when next in view
	var changed = false;
	// The view `cull` was given, in the map's pixels, or null for the scene's; one rectangle, written over
	var cullRect:Null<PixelRect> = null;
	// The chunks shown last: every one, or those the view reached (`shownChunks`; `nextShown` the
	// list the next culling fills, the two swapped), so culling touches the chunks that come into or
	// go out of view and no other; each culling's number, marking the chunks it found in view
	var shownAll = true;
	var shownChunks:Array<Chunk> = [];
	var nextShown:Array<Chunk> = [];
	var cullStamp = 0;
	// Per layer, how fast it scrolls with the view (`parallax:`, 1 for the map's own speed), and the
	// layers that do not scroll at 1; the view a parallax layer's cells are seen through
	var parallaxX:Array<Float> = [];
	var parallaxY:Array<Float> = [];
	var parallaxLayers:Array<Int> = [];
	final parallaxView:PixelRect = {x: 0, y: 0, w: 0, h: 0};
	// Masks of a draw pass, shared by the chunks it draws and made over `passRect` alone (the chunks
	// and a cell around them, as far as an autotile's index looks), the rectangle's corner their
	// `[0][0]`: per terrain, per level, per platform and level
	var passRect:CellRect = {x0: 0, y0: 0, x1: 0, y1: 0};
	var passTerrainMasks:Array<Null<Array<Array<Int>>>> = [];
	/** A line terrain's (`connect16`) own cells alone, within the pass (`autotileMask`); an overlay's own and those of the overlays it joins. */
	var passOwnTerrainMasks:Array<Null<Array<Array<Int>>>> = [];
	/** An overlay's own cells alone, where it draws, within the pass (`overlayWhereMask`); its autotile mask when it joins none. */
	var passOverlayOwnMasks:Array<Null<Array<Array<Int>>>> = [];
	/** Per transition with `ignore:` (as `tileset.transitions`): its terrain's mask with the ignored terrains' cells, within the pass (`transitionMask`). */
	var passTransitionMasks:Array<Null<Array<Array<Int>>>> = [];
	var passLevelMasks:Map<Int, Array<Array<Int>>> = [];
	var passPlatformMasks:Map<Int, Null<Array<Array<Int>>>> = [];
	var passHighest = -1;

	static final NO_METADATA = new BuilderResolvedSettings(null);
	static final EMPTY_ROW:Array<Int> = [];
	static final STEP_UP:TowardStep = {dx: 0, dy: -1};
	static final STEP_DOWN:TowardStep = {dx: 0, dy: 1};
	static final STEP_LEFT:TowardStep = {dx: -1, dy: 0};
	static final STEP_RIGHT:TowardStep = {dx: 1, dy: 0};
	// What a terrain's transitions are found once of: one a format, however many formats there are
	static final FORMAT_COUNT = Type.getEnumConstructs(AutotileFormat).length;
	static final scratchPoint = new h2d.col.Point();
	// Each written and read within one call that runs no callbacks, as `sceneRect` is (culling off
	// the square grid, a lifted piece's run, a layer cell's box): single-threaded, never re-entered
	static final scratchCell = new h2d.col.IPoint();
	// faceGoesOn's: never held across a call that uses it (TileMap is drawn on the main thread, not re-entrantly)
	static final scratchFace = new h2d.col.IPoint();
	static final scratchBounds = new h2d.col.Bounds();
	// The width of the columns a standing frame is cut in along its cell's lower outline (`addCut`):
	// an isometric or hex outline's 2:1 slope moves a row every two pixels
	static inline final CUT = 2;
	// One rectangle for the scene's view, written by `localRectOf` and read by `applyCulling` in the
	// same call, which runs no callbacks: `sync` is single-threaded and never re-enters it. Never
	// kept past that call (`cullRect` is the map's own).
	static final sceneRect:PixelRect = {x: 0, y: 0, w: 0, h: 0};

	// Watchdog for tests: how often a chunk being drawn asks which rise a cell takes. Gated behind
	// MULTIANIM_ALLOC_TRACK so the increment vanishes from production builds; a side's run is numbered
	// from its start, so a long cliff must not cost a walk back from every one of its cells.
	#if MULTIANIM_ALLOC_TRACK
	public static var riseLookups:Int = 0;
	#end

	// Watchdogs for tests, gated the same way: strings built as the keys of merged metadata (a
	// cell's key is looked up for every cell drawn or worked out), and the chunks a frame looks
	// at to find the dirty ones in view (every frame while one is dirty).
	#if MULTIANIM_ALLOC_TRACK
	public static var metadataKeyStrings:Int = 0;
	public static var chunkChecks:Int = 0;
	#end

	// Watchdog for tests, gated the same way: strings built for a collision's `from` (`shapeFrom`).
	// A game that reads `collisionAt` around a walker every frame asks for the same few over and over.
	#if MULTIANIM_ALLOC_TRACK
	public static var fromStrings:Int = 0;
	#end

	public function new(mapName:String, sourceName:String, def:TilemapDef, tileset:TilesetDef, tiles:TileMapTiles, ?parent:h2d.Object) {
		super(parent);
		this.mapName = mapName;
		this.sourceName = sourceName;
		this.def = def;
		this.tileset = tileset;
		this.tiles = tiles;
		chunkSize = defaultChunkSize;
		ground = new h2d.Object(this);
		actors = new h2d.Layers(this);
		overLayer = new h2d.Object(this);
		topLayer = new h2d.Object(this);
		setSource(def, tileset, tiles);
	}

	/**
		New definitions, from a hot reload: the map is drawn again, as its chunks are next in view,
		and the actors stay. A `BuilderError` for an object of several cells outside the map
		(`tilemap_object_outside`) or over another cell of its layer (`tilemap_object_overlap`).
	**/
	public function setSource(def:TilemapDef, tileset:TilesetDef, tiles:TileMapTiles):Void {
		sourceDef = def;
		this.def = copyOf(def);
		this.tileset = tileset;
		this.tiles = tiles;
		grid = TileGrid.of(tileset.grid, tileset.tileSize, tileset.tileOffsetX, tileset.tileOffsetY);
		tileSize = grid.tileWidth;
		lift = grid.kind == Orthogonal ? 0 : (tileset.lift != null ? tileset.lift : grid.tileHeight / 2);
		if (grid.kind != Orthogonal)
			checkNoQuarterTurns(tileset, tiles);
		width = def.width;
		height = def.height;
		terrainMetadata = [for (t in tileset.terrains) tiles.metadata(t.metadata)];
		rampDefs = tileset.ramps != null ? tileset.ramps : [];
		rampTops = Lambda.exists(rampDefs, r -> r.top != null);
		rampTopOverlays = Lambda.exists(rampDefs, r -> r.topOuterLeft != null || r.topOuterRight != null || r.topBesideLeft != null
			|| r.topBesideRight != null);
		bridgeDefs = tileset.bridges != null ? tileset.bridges : [];
		bridgeSpan = 0;
		for (b in bridgeDefs)
			if (b.span > bridgeSpan) bridgeSpan = b.span;
		riseSpan = 0;
		for (r in tileset.rises)
			if (r.span > riseSpan) riseSpan = r.span;
		inline function piecesOf(several:Null<Array<String>>, one:Null<String>):Array<String>
			return several != null ? several : one != null ? [one] : [];
		riseLefts = [for (r in tileset.rises) piecesOf(r.lefts, r.left)];
		riseRights = [for (r in tileset.rises) piecesOf(r.rights, r.right)];
		riseOuterLefts = [for (r in tileset.rises) piecesOf(r.outerLefts, r.outerLeft)];
		riseOuterRights = [for (r in tileset.rises) piecesOf(r.outerRights, r.outerRight)];
		riseNumbered = [for (i in 0...tileset.rises.length) tileset.rises[i].sides.length > 1 || riseLefts[i].length > 1];
		riseEnds = 1;
		for (list in [riseLefts, riseRights, riseOuterLefts, riseOuterRights])
			for (pieces in list)
				if (pieces.length > riseEnds) riseEnds = pieces.length;
		for (k in 0...fromCache.length)
			fromCache[k] = null;
		// the rises' metadata, then the ramps', a ramp's at `rises.length` + its index (`sideRises`),
		// then the bridges', a bridge's after every ramp's
		riseMetadata = [for (r in tileset.rises) tiles.metadata(r.metadata)];
		for (r in rampDefs)
			riseMetadata.push(tiles.metadata(r.metadata));
		for (b in bridgeDefs)
			riseMetadata.push(tiles.metadata(b.metadata));
		terrainSettings = [for (m in terrainMetadata) m != null ? new BuilderResolvedSettings(m) : NO_METADATA];
		terrainCollide = [for (t in tileset.terrains) t.collide];
		riseCollide = [for (r in tileset.rises) r.collide];
		for (r in rampDefs)
			riseCollide.push(r.collide);
		for (b in bridgeDefs)
			riseCollide.push(b.collide);
		risePieceCollide = [for (r in tileset.rises) r.collidePieces];
		anyRiseCollide = Lambda.exists(riseCollide, c -> c != null) || Lambda.exists(risePieceCollide, c -> c != null);
		pieceCollide = [];
		pieceFormat = [];
		for (t in tileset.terrains) {
			final collideOf = tiles.autotileCollide;
			final shapes = t.autotiles.length > 0 && collideOf != null ? collideOf(t.autotiles[0]) : null;
			pieceCollide.push(shapes);
			pieceFormat.push(shapes != null ? tiles.autotileFormat(t.autotiles[0]) : null);
		}
		mergedSettings = [];
		mergedByKey = [];
		terrainFrames = [for (t in tileset.terrains) t.cells != null ? framesOf(t.atlas ?? tileset.atlas, t.cells) : null];
		terrainOffsetX = [for (t in tileset.terrains) t.offsetX ?? 0];
		terrainOffsetY = [for (t in tileset.terrains) t.offsetY ?? 0];
		pieceFrames = [];
		edgeNames = [];
		if (tileset.edge != null)
			edgeNames.push(tileset.edge);
		for (name in tileset.edges)
			if (!edgeNames.contains(name)) edgeNames.push(name);
		transitionFrom = [for (t in tileset.transitions) terrainIndexOf(t.from)];
		transitionIgnored = [
			for (t in tileset.transitions)
				t.ignore == null || t.ignore.length == 0 ? null : [for (terrain in tileset.terrains) t.ignore.contains(terrain.name)].concat([t.ignore.contains("none")])
		];
		animClocks = [
			for (t in tileset.terrains)
				{time: 0.0, index: 0, frames: t.autotiles.length, seconds: (t.duration != null ? t.duration : 1000) / 1000}
		];
		final cellClocks:Map<String, Int> = [];
		final cells = width * height;
		readLegend();
		writtenGround = [for (cy in 0...height) for (cx in 0...width) groundOfChar(this.def.terrain[cy].charAt(cx))];
		terrainIndex = writtenGround.copy();
		rimGround = [for (t in tileset.terrains) t.rim != null ? terrainIndexOf(t.rim) : -1];
		anyRim = Lambda.exists(rimGround, r -> r >= 0);
		levelBlockW = tileset.levelBlockW ?? 1;
		levelBlockH = tileset.levelBlockH ?? 1;
		gapOverlayVersion = -1;
		overlayCombo = [for (cy in 0...height) for (cx in 0...width) overlaysOfChar(this.def.terrain[cy].charAt(cx))];
		overlayBits = [for (combo in overlayCombo) overlayComboBits[combo]];
		platformNames = [];
		for (_ => platform in this.def.levelPlatforms)
			if (!platformNames.contains(platform)) platformNames.push(platform);
		final levels = this.def.levels;
		levelIndex = [for (cy in 0...height) for (cx in 0...width) levels.length > 0 ? levelOf(this.def.levelLegend, levels[cy].charAt(cx)) : 0];
		platformIndex = [
			for (cy in 0...height)
				for (cx in 0...width)
					levels.length > 0 ? platformNames.indexOf(this.def.levelPlatforms.get(levels[cy].charAt(cx))) : -1
		];
		final levelRamps = this.def.levelRamps;
		rampIndex = [
			for (cy in 0...height)
				for (cx in 0...width)
					levels.length > 0 && levelRamps != null ? rampIndexOf(levelRamps.get(levels[cy].charAt(cx))) : -1
		];
		cutDefs = tileset.cuts != null ? tileset.cuts : [];
		final levelCuts = this.def.levelCuts;
		cutIndex = [
			for (cy in 0...height)
				for (cx in 0...width)
					levels.length > 0 && levelCuts != null ? cutIndexOf(levelCuts.get(levels[cy].charAt(cx))) : -1
		];
		final levelBridges = this.def.levelBridges;
		bridgeIndex = [
			for (cy in 0...height)
				for (cx in 0...width)
					levels.length > 0 && levelBridges != null ? bridgeIndexOf(levelBridges.get(levels[cy].charAt(cx))) : -1
		];
		readBridges();
		checkLevelBlocks();
		rampCover = [for (_ in 0...cells) -1];
		rampHigh = [for (_ in 0...cells) -1];
		rampToward = [for (_ in 0...cells) -1];
		rampFrom = [for (_ in 0...cells) -1];
		final cellMetadata:Map<String, ResolvedSettings> = [for (c in tileset.cells) c.name => tiles.metadata(c.metadata)];
		layerEntries = [];
		layerEntryOf = [];
		anyCornerCollide = false;
		for (l in this.def.layers) {
			final ownSheet = l.sheet;
			final entries:Array<LayerEntry> = [];
			final of:Map<String, Int> = [];
			// the legend's cells, then those only a rule places, each with its turn
			final names:Array<String> = [];
			final turnOf:Array<Int> = [];
			final legendTurns = l.turns;
			// the layer's offset, past each cell's own
			final ldx = l.offsetX;
			final ldy = l.offsetY;
			final layerDx = ldx != null ? ldx : 0;
			final layerDy = ldy != null ? ldy : 0;
			for (ch => name in l.legend) {
				of.set(ch, names.length);
				names.push(name);
				turnOf.push(legendTurns != null && legendTurns.exists(ch) ? legendTurns.get(ch) : 0);
			}
			if (l.rules != null)
				for (rule in l.rules)
					for (k in 0...rule.cells.length) {
						final turn = rule.turns != null ? rule.turns[k] : 0;
						var known = false;
						for (n in 0...names.length)
							if (names[n] == rule.cells[k] && turnOf[n] == turn) known = true;
						if (!known) {
							names.push(rule.cells[k]);
							turnOf.push(turn);
						}
					}
			for (n in 0...names.length) {
				final name = names[n];
				final turn = turnOf[n];
				final cell = cellDef(name);
				final autotile = cell != null ? cell.autotile : null;
				final plain = autotile != null ? autotilePieces(autotile) : ownSheet != null ? framesOf(ownSheet, name, true) : tilesetCellFrames(cell, name);
				// flipped, then turned: a half turn is both flips
				var flipX = (turn & Autotile.FLIP_X) != 0;
				var flipY = (turn & Autotile.FLIP_Y) != 0;
				var turns = Autotile.rotationOf(turn);
				if (turns == 2) {
					flipX = !flipX;
					flipY = !flipY;
					turns = 0;
				}
				if (turn != 0)
					checkTurn(l.name, name, cell, autotile, plain, turns);
				final frames = flipX || flipY ? [for (f in plain) flippedFrame(f, flipX, flipY)] : plain;
				entries.push({
					turn: turn,
					turns: turns,
					collide: cell != null && cell.collide != null ? turnedCollide(cast cell.collide, flipX, flipY, turns, tileSize * (cell.width ?? 1),
						tileSize * (cell.height ?? 1)) : null,
					pieces: autotile != null && tiles.autotileCollide != null ? tiles.autotileCollide(autotile) : null,
					name: name,
					frames: frames,
					draw: cell != null && cell.draw != null ? cell.draw : (l.draw != null ? l.draw : "under"),
					anchorX: cell != null && cell.anchorX != null ? cell.anchorX : 0,
					anchorY: cell != null && cell.anchorY != null ? cell.anchorY : 0,
					cell: cell,
					metadata: cellMetadata.get(name),
					offsetX: (cell != null && cell.offsetX != null ? cell.offsetX : 0) + layerDx,
					offsetY: (cell != null && cell.offsetY != null ? cell.offsetY : 0) + layerDy,
					clock: cellClockOf(cell, frames, cellClocks),
					countsAs: cell != null && cell.countsAs != null ? terrainIndexOf(cell.countsAs) : -1,
					autotile: autotile,
				});
			}
			layerEntries.push(entries);
			layerEntryOf.push(of);
			if (l.on == "corners" && Lambda.exists(entries, e -> e.collide != null || e.pieces != null))
				anyCornerCollide = true;
		}
		readParallax();
		hasSideCells = false;
		// a terrain's offset reaches past its chunk too, as a cell's does
		var cellOffset = 0;
		for (i in 0...terrainOffsetX.length) {
			final reach = Std.int(Math.abs(terrainOffsetX[i]) + Math.abs(terrainOffsetY[i]));
			if (reach > cellOffset) cellOffset = reach;
		}
		for (entries in layerEntries)
			for (e in entries) {
				if (e.draw == "side") hasSideCells = true;
				if (e.draw == "side" && e.clock >= 0)
					throw BuilderError.of('tilemap $mapName: cell ' + e.name + ' plays its frames (fps:), and a layer draws it in place of a side, where its frames are its pieces',
						"tilemap_cell_fps");
				final reach = Std.int(Math.abs(e.offsetX) + Math.abs(e.offsetY));
				if (reach > cellOffset) cellOffset = reach;
			}
		layerCell = [];
		covers = [];
		cornerCell = [];
		for (li in 0...this.def.layers.length)
			readLayer(li);
		anyJoins = false;
		for (entries in layerEntries)
			for (e in entries)
				if (e.countsAs >= 0) anyJoins = true;
		joinedIndex = [for (_ in 0...cells) -1];
		if (anyJoins)
			readJoins({x0: 0, y0: 0, x1: width, y1: height});
		sides = [for (_ in 0...cells) 0];
		sideRises = [for (_ in 0...cells) -1];
		sideRole = [for (_ in 0...cells) -1];
		metadata = [for (_ in 0...cells) NO_METADATA];
		// the metadata keys fit an Int while the combinations of sources do
		var combinations = (tileset.terrains.length + 1.0) * overlayComboBits.length * (riseMetadata.length + 1.0);
		for (entries in layerEntries)
			combinations *= entries.length + 1.0;
		intMetadataKeys = combinations <= 2147483647.0;
		objectReach = 0;
		for (li in 0...layerEntries.length)
			for (e in layerEntries[li]) {
				// a corner's piece is centred on the corner, half a cell past its chunk's cells
				final reach = reachOf(e) + (cornerCell[li] != null ? 1 : 0);
				if (reach > objectReach) objectReach = reach;
			}
		// on the square grid the tileset's offset moves every tile that far past its chunk too
		cullMargin = (grid.kind == Orthogonal ? (1 + objectReach) * tileSize + Std.int(Math.abs(grid.offsetX) + Math.abs(grid.offsetY)) : marginOffGrid())
			+ cellOffset;
		readRises();
		// the rims, once the rises are known: a ramp counts as the level it climbs to
		if (anyRim)
			for (cy in 0...height)
				for (cx in 0...width)
					terrainIndex[cy * width + cx] = groundDrawnAt(cx, cy);
		checkRamps();
		checkCuts();
		checkBridges();
		makePasses();
		makeChunks();
		readRules();
	}

	/**
		Each layer's `parallax:` (`BuilderError` `tilemap_layer_parallax`): on the square grid, of a
		layer whose cells are drawn under the actors, over them or on top, in its own passes; a cell
		among the actors or in a side's place is sorted and drawn with the map, where it stands.
	**/
	function readParallax():Void {
		parallaxX = [];
		parallaxY = [];
		parallaxLayers = [];
		for (li in 0...def.layers.length) {
			final l = def.layers[li];
			final lx = l.parallaxX;
			final ly = l.parallaxY;
			final px:Float = lx != null ? lx : 1.0;
			final py:Float = ly != null ? ly : px;
			parallaxX.push(px);
			parallaxY.push(py);
			if (px == 1 && py == 1)
				continue;
			final where = 'tilemap $mapName: layer ' + l.name + ': parallax: ';
			if (grid.kind != Orthogonal)
				throw BuilderError.of(where + 'is on the square grid, where a layer\'s cells are drawn in its own passes', "tilemap_layer_parallax");
			for (e in layerEntries[li])
				if (e.draw == "actors" || e.draw == "side")
					throw BuilderError.of(where + 'cell ' + e.name + ' is drawn ' + (e.draw == "side" ? 'in place of a side' : 'among the actors')
						+ ', sorted with the map where it stands; a layer that scrolls at its own speed draws its cells under, over or on top: draw: on the layer, or on the cell for an object of several cells (drawn among the actors unless its cell says)',
						"tilemap_layer_parallax");
			parallaxLayers.push(li);
		}
	}

	/** A layer's passes moved by `(1 - parallax)` times the view's top-left: its cells scroll at their own speed. **/
	function placeParallax(viewX:Float, viewY:Float):Void {
		for (li in parallaxLayers) {
			final dx = viewX * (1 - parallaxX[li]);
			final dy = viewY * (1 - parallaxY[li]);
			passes[underPass + li].setPosition(dx, dy);
			passes[overPass + li].setPosition(dx, dy);
			passes[topPass + li].setPosition(dx, dy);
		}
	}

	/** A layer's entry of a cell turned so (the legend's, or one a rule placed); -1 for none. **/
	function entryOf(li:Int, name:String, turn:Int):Int {
		final entries = layerEntries[li];
		for (e in 0...entries.length)
			if (entries[e].name == name && entries[e].turn == turn) return e;
		return -1;
	}

	/**
		What a turned cell must be (`BuilderError` `tilemap_cell_turn`): not drawn by an autotile, whose
		piece joins it to the cells beside it; turned a quarter only on the square grid, its frames and
		its size square, so it stands where it did.
	**/
	function checkTurn(layer:String, name:String, cell:Null<TilesetCellDef>, autotile:Null<String>, frames:Array<MapFrame>, turns:Int):Void {
		final where = 'tilemap $mapName: layer $layer: ';
		if (autotile != null)
			throw BuilderError.of(where + 'cell $name is drawn by its autotile $autotile, its piece joined to the same cell beside it: it is not flipped or turned',
				"tilemap_cell_turn");
		if (turns == 0)
			return;
		if (grid.kind != Orthogonal)
			throw BuilderError.of(where + 'cell $name is turned a quarter (rot90, rot270), which is on the square grid; flipX, flipY and rot180 are on any', "tilemap_cell_turn");
		for (f in frames)
			if (f.width != f.height)
				throw BuilderError.of(where + 'cell $name is turned a quarter, and its frames are ' + f.width + 'x' + f.height + ': a frame turned a quarter is square, to stand where it did',
					"tilemap_cell_turn");
		final w = cell != null && cell.width != null ? cell.width : 1;
		final h = cell != null && cell.height != null ? cell.height : 1;
		if (w != h)
			throw BuilderError.of(where + 'cell $name is turned a quarter, and it covers $w x $h cells: an object turned a quarter covers as many cells each way', "tilemap_cell_turn");
	}

	/**
		Off the square grid, no autotile of the tileset turns a piece a quarter (`tilemap_grid`): a
		diamond or a hex turned a quarter is not one. Every autotile it draws with: its terrains', its
		transitions', its edges', its platforms' tops and its cells'.
	**/
	function checkNoQuarterTurns(tileset:TilesetDef, tiles:TileMapTiles):Void {
		final turns = tiles.autotileTurnsAQuarter;
		if (turns == null)
			return;
		final names:Array<String> = [];
		for (t in tileset.terrains)
			for (a in t.autotiles) names.push(a);
		for (t in tileset.transitions)
			for (a in t.autotiles) names.push(a);
		final edge = tileset.edge;
		if (edge != null)
			names.push(edge);
		for (e in tileset.edges)
			names.push(e);
		for (p in tileset.platforms) {
			final top = p.edge;
			if (top != null)
				names.push(top);
		}
		for (c in tileset.cells) {
			final a = c.autotile;
			if (a != null)
				names.push(a);
		}
		for (name in names)
			if (turns(name))
				throw BuilderError.of('tilemap $mapName: autotile $name turns a piece a quarter (rot90, rot270), which is on the square grid; its tileset '
					+ 'lays its tiles on the ' + grid.kind + ' grid, where flipX, flipY and rot180 are', "tilemap_grid");
	}

	/** A frame flipped in place: a trimmed picture to the other side of its frame, as an autotile's mapping flips one. **/
	static function flippedFrame(f:MapFrame, flipX:Bool, flipY:Bool):MapFrame {
		final tile = f.tile;
		final placed = tile.clone();
		// Heaps' flips mirror the tile about its origin, moving dx/dy a tile back: put it in its frame
		if (flipX) placed.flipX();
		if (flipY) placed.flipY();
		placed.dx = flipX ? f.width - tile.dx - tile.width : tile.dx;
		placed.dy = flipY ? f.height - tile.dy - tile.height : tile.dy;
		return {tile: placed, width: f.width, height: f.height};
	}

	/** A cell's shape turned as the cell is: flipped, then turned a quarter clockwise `turns` times, in its box of `w` x `h` pixels (a quarter turn only of a square one). **/
	static function turnedCollide(c:TileCollide, flipX:Bool, flipY:Bool, turns:Int, w:Float, h:Float):TileCollide {
		// sides top 0, right 1, bottom 2, left 3; corners nw 0, ne 1, se 2, sw 3: both clockwise
		inline function side(v:Int):Int {
			if (flipX && (v == 1 || v == 3)) v = 4 - v;
			if (flipY && (v == 0 || v == 2)) v = 2 - v;
			return (v + turns) % 4;
		}
		inline function corner(v:Int):Int {
			if (flipX) v = v == 0 ? 1 : v == 1 ? 0 : v == 2 ? 3 : 2;
			if (flipY) v = 3 - v;
			return (v + turns) % 4;
		}
		return switch c {
			case CollideHalf(v): CollideHalf(side(v));
			// its inset goes with its side: in from wherever that side now is
			case CollideOneWay(v, inset): CollideOneWay(side(v), inset);
			case CollideSlope(v): CollideSlope(corner(v));
			case CollidePoly(points):
				final out:Array<Float> = [];
				var i = 0;
				while (i + 1 < points.length) {
					var x = points[i];
					var y = points[i + 1];
					if (flipX) x = w - x;
					if (flipY) y = h - y;
					for (_ in 0...turns) {
						final t = x;
						x = h - y;
						y = t;
					}
					out.push(x);
					out.push(y);
					i += 2;
				}
				CollidePoly(out);
			default: c;
		};
	}

	/** A turn as written: `flipX`, `flipY`, `rot90`, `rot180`, `rot270`, those it has in that order; "" for none. **/
	public static function turnWords(turn:Int):String {
		final words:Array<String> = [];
		if ((turn & Autotile.FLIP_X) != 0) words.push("flipX");
		if ((turn & Autotile.FLIP_Y) != 0) words.push("flipY");
		final q = Autotile.rotationOf(turn);
		if (q != 0) words.push("rot" + (q * 90));
		return words.join(" ");
	}

	/**
		Every layer's rules read against the tileset (`BuilderError` `tilemap_rule` for a name it has not)
		and applied to the whole map: a layer's own cells are those its rows have (a space included only
		where a rule could place nothing over it is left alone; see `applyRules`).
	**/
	function readRules():Void {
		layerRules = [];
		layerOwn = [];
		ruleReach = 0;
		for (li in 0...def.layers.length) {
			final l = def.layers[li];
			final rules = l.rules;
			if (rules == null || rules.length == 0) {
				layerRules.push(null);
				layerOwn.push(null);
				continue;
			}
			final plans:Array<RulePlan> = [];
			for (rule in rules) {
				final entries = [for (k in 0...rule.cells.length) entryOf(li, rule.cells[k], rule.turns != null ? rule.turns[k] : 0)];
				final sums:Array<Float> = [];
				var total = 0.0;
				for (w in rule.weights) {
					total += w;
					sums.push(total);
				}
				for (e in entries) {
					final cell = layerEntries[li][e].cell;
					final w = cell != null && cell.width != null ? cell.width : 1;
					final h = cell != null && cell.height != null ? cell.height : 1;
					final reach = (w > h ? w : h);
					if (reach > ruleReach) ruleReach = reach;
				}
				plans.push({
					on: ruleTerrains(l.name, rule, "on", rule.on),
					beside: rule.beside != null ? ruleTerrains(l.name, rule, "beside", rule.beside) : null,
					notBeside: rule.notBeside != null ? ruleTerrains(l.name, rule, "not beside", rule.notBeside) : null,
					toward: ruleToward(l.name, rule),
					levelMin: rule.levelMin != null ? rule.levelMin : -2147483647,
					levelMax: rule.levelMax != null ? rule.levelMax : 2147483647,
					chance: rule.chance,
					entries: entries,
					sums: sums,
				});
			}
			layerRules.push(plans);
			// the rows' own cells: every character that is not a space
			final own = [for (cy in 0...height) for (cx in 0...width) l.rows[cy].charAt(cx) != " "];
			layerOwn.push(own);
			applyRules(li, {x0: 0, y0: 0, x1: width, y1: height});
		}
		// the chunks resolved while the rules read the sides know nothing of the cells placed since
		if (Lambda.exists(layerRules, r -> r != null)) {
			if (anyJoins)
				readJoins({x0: 0, y0: 0, x1: width, y1: height});
			touchChunks(0, chunkCols - 1, 0, chunkRows - 1);
		}
	}

	/**
		A rule's terrain names by index; `BuilderError` `tilemap_rule` for one the tileset has not.
		`none` is a name in every list: a cell with no ground and no overlay.
	**/
	function ruleTerrains(layer:String, rule:TilemapRuleDef, key:String, names:Array<String>):RuleTerrains {
		final grounds = [for (_ in tileset.terrains) false];
		var overlays = 0;
		var none = false;
		for (name in names) {
			if (name == "none") {
				none = true;
				continue;
			}
			final i = terrainIndexOf(name);
			if (i < 0)
				throw BuilderError.of('tilemap $mapName: layer $layer: the rule' + (rule.line != null ? ' on line ' + rule.line : '') + ' has $key: $name, which is not a terrain of tileset '
					+ tilesetWords() + ' (' + [for (t in tileset.terrains) t.name].join(", ") + ', or none)', "tilemap_rule");
			if (overlayBitOf[i] != 0)
				overlays |= overlayBitOf[i];
			else
				grounds[i] = true;
		}
		return {grounds: grounds, overlays: overlays, none: none};
	}

	/**
		A rule's `above:`, `below:`, `left:`, `right:` (and `not` forms) read against the tileset, null
		for a rule with none; `BuilderError` `tilemap_rule` off the square grid, where the screen's
		four directions are no cell's neighbours.
	**/
	function ruleToward(layer:String, rule:TilemapRuleDef):Null<Array<RuleToward>> {
		final written = rule.toward;
		if (written == null || written.length == 0)
			return null;
		final words = ["above", "right", "below", "left"];
		if (grid.kind != Orthogonal) {
			final first = written[0];
			throw BuilderError.of('tilemap $mapName: layer $layer: the rule' + (rule.line != null ? ' on line ' + rule.line : '') + ' has ' + (first.not ? "not " : "") + words[first.dir]
				+ ':, the cell\'s one neighbour that way on the screen, which is for the square grid; on the ' + (grid.kind == Isometric ? "isometric" : "hex")
				+ ' grid a cell has no neighbour straight above, below, left or right of it: beside: reads all of its neighbours', "tilemap_rule");
		}
		return [for (t in written) {
			dx: t.dir == 1 ? 1 : t.dir == 3 ? -1 : 0,
			dy: t.dir == 0 ? -1 : t.dir == 2 ? 1 : 0,
			not: t.not,
			terrains: ruleTerrains(layer, rule, (t.not ? "not " : "") + words[t.dir], t.names)
		}];
	}

	/** Whether a cell is one of a rule's terrains, as `on:` reads it: an overlay on it where it has one, else its ground (`none`: neither). **/
	inline function ruleIsOn(t:RuleTerrains, index:Int):Bool {
		final bits = overlayBits[index];
		if (bits != 0)
			return (bits & t.overlays) != 0;
		final g = terrainIndex[index];
		return g >= 0 ? t.grounds[g] : t.none;
	}

	/** Whether a cell has one of a rule's terrains at all, as `beside:` reads it: its ground or an overlay on it (`none`: it has neither). **/
	inline function ruleHas(t:RuleTerrains, index:Int):Bool {
		final g = terrainIndex[index];
		final bits = overlayBits[index];
		return (bits & t.overlays) != 0 || (g >= 0 ? t.grounds[g] : bits == 0 && t.none);
	}

	/** Whether the cell at (x, y) has one of the terrains; outside the map is `none` and no terrain. **/
	inline function ruleHasAt(t:RuleTerrains, x:Int, y:Int):Bool {
		return inside(x, y) ? ruleHas(t, y * width + x) : t.none;
	}

	/** Whether any neighbour of a cell (8, or 6 on the hex grid) has one of the terrains; one outside the map is `none`. **/
	function ruleBeside(t:RuleTerrains, cx:Int, cy:Int):Bool {
		for (d in 0...grid.neighbourCount)
			if (ruleHasAt(t, grid.neighbourX(cx, cy, d), grid.neighbourY(cx, cy, d)))
				return true;
		return false;
	}

	/** Whether each of a rule's directions holds for the cell: the one neighbour there has one of its terrains, or with `not` none. **/
	function ruleTowardHolds(toward:Array<RuleToward>, cx:Int, cy:Int):Bool {
		for (t in toward)
			if (ruleHasAt(t.terrains, cx + t.dx, cy + t.dy) == t.not)
				return false;
		return true;
	}

	/**
		Whether a rule may stand a cell on (cx, cy): the cell is one of its terrains, at its level, with
		nothing drawn over it on the square grid (a side, a ramp, a cut, a bridge), free in the layer and
		not the map's own.
	**/
	function ruleCellFree(li:Int, plan:RulePlan, cx:Int, cy:Int):Bool {
		if (!inside(cx, cy))
			return false;
		final index = cy * width + cx;
		if (covers[li][index] >= 0 || layerOwn[li][index] || !ruleIsOn(plan.on, index))
			return false;
		final level = levelIndex[index];
		if (level < plan.levelMin || level > plan.levelMax)
			return false;
		if (grid.kind == Orthogonal && def.levels.length > 0) {
			if (sideAt(cx, cy) != 0)
				return false;
			if ((rampIndex.length > 0 && rampIndex[index] >= 0) || (cutIndex.length > 0 && cutIndex[index] >= 0)
				|| (bridgeIndex.length > 0 && bridgeIndex[index] >= 0))
				return false;
		}
		return true;
	}

	/**
		Places the rules' cells of a layer whose anchors are in a rectangle, row by row: on a cell no
		earlier rule filled, the first rule it meets whose chance comes up places one of its cells,
		drawn by weight. The draws are the cell's own (the layer's seed, the rule, the cell), so a cell
		draws the same however the map got there. An object of several cells needs each cell it covers
		free and on the rule's terrains, else none is placed.
	**/
	function applyRules(li:Int, r:CellRect):Void {
		final plans = layerRules[li];
		if (plans == null)
			return;
		final l = def.layers[li];
		final seed = l.seed != null ? l.seed : 0;
		final at = layerCell[li];
		final cover = covers[li];
		final entries = layerEntries[li];
		for (cy in r.y0...r.y1)
			for (cx in r.x0...r.x1) {
				final index = cy * width + cx;
				if (cover[index] >= 0 || layerOwn[li][index])
					continue;
				for (ri in 0...plans.length) {
					final plan = plans[ri];
					if (!ruleCellFree(li, plan, cx, cy))
						continue;
					if (plan.beside != null && !ruleBeside(plan.beside, cx, cy))
						continue;
					if (plan.notBeside != null && ruleBeside(plan.notBeside, cx, cy))
						continue;
					// an object of several cells is tested from its anchor, as beside: is
					final toward = plan.toward;
					if (toward != null && !ruleTowardHolds(toward, cx, cy))
						continue;
					final draw = (seed * 31 + ri * 7919) | 0;
					if (plan.chance < 1 && RoughEdge.hash(draw, cx, cy) >= plan.chance)
						continue;
					final roll = RoughEdge.hash(draw ^ 0x5BD1E995, cx, cy) * plan.sums[plan.sums.length - 1];
					var pick = 0;
					while (pick < plan.sums.length - 1 && roll >= plan.sums[pick])
						pick++;
					final e = plan.entries[pick];
					final foot = footprintOf(entries[e].cell, cx, cy);
					var fits = true;
					for (y in foot.y0...foot.y1) {
						for (x in foot.x0...foot.x1)
							if ((x != cx || y != cy) && !ruleCellFree(li, plan, x, y)) {
								fits = false;
								break;
							}
						if (!fits) break;
					}
					if (!fits)
						continue;
					at[index] = e;
					fillCover(cover, foot, index);
					break;
				}
			}
	}

	/**
		A cell's terrain or level changed: the rules' cells near it placed again (those of the map's own
		left alone), and the chunks they are in drawn again.
	**/
	function refreshRules(cx:Int, cy:Int):Void {
		if (ruleReach == 0)
			return;
		final reach = ruleReach + 1;
		final r:CellRect = {
			x0: cx - reach < 0 ? 0 : cx - reach,
			y0: cy - reach < 0 ? 0 : cy - reach,
			x1: cx + reach + 1 > width ? width : cx + reach + 1,
			y1: cy + reach + 1 > height ? height : cy + reach + 1
		};
		for (li in 0...layerRules.length) {
			if (layerRules[li] == null)
				continue;
			final at = layerCell[li];
			final cover = covers[li];
			final own = layerOwn[li];
			// the rules' anchors in it taken away, then placed again
			for (y in r.y0...r.y1)
				for (x in r.x0...r.x1) {
					final index = y * width + x;
					if (at[index] < 0 || own[index])
						continue;
					fillCover(cover, footprintOf(layerEntries[li][at[index]].cell, x, y), -1);
					at[index] = -1;
				}
			applyRules(li, r);
		}
		if (anyJoins)
			readJoins({x0: r.x0 - ruleReach < 0 ? 0 : r.x0 - ruleReach, y0: r.y0 - ruleReach < 0 ? 0 : r.y0 - ruleReach, x1: r.x1, y1: r.y1});
		touchRect(r, ruleReach + 1);
	}

	/** A ramp's index in the tileset (`rampDefs`), -1 for none. **/
	function rampIndexOf(name:Null<String>):Int {
		if (name == null)
			return -1;
		for (i in 0...rampDefs.length)
			if (rampDefs[i].name == name) return i;
		return -1;
	}

	/** Every ramp cell where a higher cell's side falls, as the map is read: else a `BuilderError` (`tilemap_ramp`). **/
	function checkRamps():Void {
		for (cy in 0...height)
			for (cx in 0...width) {
				final r = rampIndex[cy * width + cx];
				if (r >= 0 && rampTopAt(cx, cy) < 0)
					throw BuilderError.of('tilemap $mapName: the ramp ' + rampDefs[r].name + ' at ($cx, $cy) is where no side falls: put it on the first cell beyond a higher cell, toward a direction the tileset draws sides',
						"tilemap_ramp");
			}
	}

	/**
		The level of the higher cell whose side falls on a ramp cell, the first cell beyond it toward
		a rise's direction (the highest of several); -1 when no side falls there.
	**/
	function rampTopAt(cx:Int, cy:Int):Int {
		var top = -1;
		for (ti in 0...towardNames.length) {
			final step = towardStep(towardNames[ti]);
			final hx = cx - step.dx;
			final hy = cy - step.dy;
			if (riseIndexAt(hx, hy, ti, step.dx, step.dy) >= 0) {
				final level = levelIndex[hy * width + hx];
				if (level > top) top = level;
			}
		}
		return top;
	}

	/** A cut's index in the tileset (`cutDefs`), -1 for none. **/
	function cutIndexOf(name:Null<String>):Int {
		if (name == null)
			return -1;
		for (i in 0...cutDefs.length)
			if (cutDefs[i].name == name) return i;
		return -1;
	}

	static final CUT_CORNERS = ["nw", "ne", "sw", "se"];
	// the most pieces a corner has: one for 45°, two for 2:1
	static inline final CUT_RUN = 2;

	/** A cut's pieces for a corner (0 nw, 1 ne, 2 sw, 3 se), left to right; null when it has none. **/
	static function cutPieces(cut:TilesetCutDef, corner:Int):Null<Array<String>> {
		return switch corner {
			case 0: cut.nw;
			case 1: cut.ne;
			case 2: cut.sw;
			default: cut.se;
		};
	}

	/** The faces under a bottom corner's pieces (2 sw, 3 se), left to right; null for a top corner or none. **/
	static function cutFaces(cut:TilesetCutDef, corner:Int):Null<Array<String>> {
		return corner == 2 ? cut.faceSW : corner == 3 ? cut.faceSE : null;
	}

	/** Whether a cell stands lower than `level` (outside the map it does not). **/
	inline function lowerThan(cx:Int, cy:Int, level:Int):Bool {
		return inside(cx, cy) && seenLevel(cy * width + cx) < level;
	}

	/** The corner of a cell whose two sides face lower ground: 0 nw, 1 ne, 2 sw, 3 se; -1 for none, -2 for several. **/
	function openCorner(cx:Int, cy:Int):Int {
		final level = levelIndex[cy * width + cx];
		final n = lowerThan(cx, cy - 1, level);
		final s = lowerThan(cx, cy + 1, level);
		final w = lowerThan(cx - 1, cy, level);
		final e = lowerThan(cx + 1, cy, level);
		var found = -1;
		var count = 0;
		if (n && w) {
			found = 0;
			count++;
		}
		if (n && e) {
			found = 1;
			count++;
		}
		if (s && w) {
			found = 2;
			count++;
		}
		if (s && e) {
			found = 3;
			count++;
		}
		return count > 1 ? -2 : found;
	}

	/**
		Whether the cell beside a 2:1 corner (cx, cy) along the rim, on the corner's open side (east
		of nw/sw, west of ne/se), carries the corner's other piece: a cell of the ground at the same
		level, not a cut itself, whose side toward the corner's lower ground (north for nw/ne, south
		for sw/se) faces lower ground too.
	**/
	function cutRunGoesOn(cx:Int, cy:Int, corner:Int):Bool {
		final x = corner == 0 || corner == 2 ? cx + 1 : cx - 1;
		if (!inside(x, cy))
			return false;
		final i = cy * width + x;
		final level = levelIndex[cy * width + cx];
		return levelIndex[i] == level && platformIndex[i] < 0 && cutIndex[i] < 0 && lowerThan(x, corner < 2 ? cy - 1 : cy + 1, level);
	}

	/** A marked cut cell's cut and corner (`cut * 4 + corner`) where it draws: one open corner, the cut's pieces for it, room for its run; else -1. **/
	function cutCornerAt(cx:Int, cy:Int):Int {
		final i = cy * width + cx;
		final cut = cutIndex[i];
		if (cut < 0 || platformIndex[i] >= 0)
			return -1;
		final corner = openCorner(cx, cy);
		if (corner < 0)
			return -1;
		final pieces = cutPieces(cutDefs[cut], corner);
		if (pieces == null || (pieces.length > 1 && !cutRunGoesOn(cx, cy, corner)))
			return -1;
		return cut * 4 + corner;
	}

	/** How many pieces a corner of a cut has (`cut * 4 + corner`, as `cutCornerAt` gives it). **/
	function cutRunOf(at:Int):Int {
		final pieces = cutPieces(cutDefs[Std.int(at / 4)], at % 4);
		return pieces != null ? pieces.length : 0;
	}

	/**
		The cut piece a cell draws: -1 for none, else `(cut * 4 + corner) * CUT_RUN` + its place among
		the corner's pieces, left to right: the marked corner cell, or the cell beside a 2:1 corner.
	**/
	function cutPieceAt(cx:Int, cy:Int):Int {
		if (cutDefs.length == 0 || !inside(cx, cy))
			return -1;
		final own = cutCornerAt(cx, cy);
		if (own >= 0) {
			final corner = own % 4;
			return own * CUT_RUN + (corner == 0 || corner == 2 ? 0 : cutRunOf(own) - 1);
		}
		// beside a 2:1 corner: a nw/sw corner on its left, a ne/se one on its right
		for (side in 0...2) {
			final x = side == 0 ? cx - 1 : cx + 1;
			if (!inside(x, cy))
				continue;
			final at = cutCornerAt(x, cy);
			if (at < 0 || cutRunOf(at) < 2)
				continue;
			final corner = at % 4;
			if (side == 0 && (corner == 0 || corner == 2))
				return at * CUT_RUN + 1;
			if (side == 1 && (corner == 1 || corner == 3))
				return at * CUT_RUN;
		}
		return -1;
	}

	/**
		Whether a bottom corner's cut piece on (cx, cy) (`v` as `cutPieceAt` gives it) goes on up a
		staircase: the same cut's same corner a run across and a row up (sw to the left, se to the
		right), so the slant leaves the cell into it.
	**/
	function cutJoined(cx:Int, cy:Int, v:Int):Bool {
		final at = Std.int(v / CUT_RUN);
		final corner = at % 4;
		if (corner < 2)
			return false;
		final run = cutRunOf(at);
		final along = v % CUT_RUN;
		final cornerX = cx - (corner == 2 ? along : along - (run - 1));
		final x = corner == 2 ? cornerX - run : cornerX + run;
		return inside(x, cy - 1) && cutCornerAt(x, cy - 1) == at;
	}

	/** The corner a cell's cut piece cuts (0 nw … 3 se), -1 for none. **/
	inline function cutCornerOf(cx:Int, cy:Int):Int {
		final v = cutPieceAt(cx, cy);
		return v < 0 ? -1 : Std.int(v / CUT_RUN) % 4;
	}

	/**
		The cut corner's piece on a cell (a levels legend's `"/": cut slope` on a level's corner, and
		for 2:1 the cell beside it along the rim), or null: the cut, its corner, the piece's place among
		the corner's and the corner cell. Read from the levels as they are; nothing is drawn.
	**/
	public function cutAt(cx:Int, cy:Int):Null<TilemapCut> {
		final v = cutPieceAt(cx, cy);
		if (v < 0)
			return null;
		final along = v % CUT_RUN;
		final at = Std.int(v / CUT_RUN);
		final corner = at % 4;
		final run = cutRunOf(at);
		final own = corner == 0 || corner == 2 ? along : along - (run - 1);
		return {
			name: cutDefs[Std.int(at / 4)].name,
			corner: CUT_CORNERS[corner],
			along: along,
			run: run,
			x: cx - own,
			y: cy
		};
	}

	/** Every cell the levels legend marks with a cut, as the map is read: a corner it can cut, else a `BuilderError` (`tilemap_cut`). **/
	function checkCuts():Void {
		if (cutDefs.length == 0)
			return;
		for (cy in 0...height)
			for (cx in 0...width) {
				final i = cy * width + cx;
				final cut = cutIndex[i];
				if (cut < 0)
					continue;
				final name = cutDefs[cut].name;
				final at = 'tilemap $mapName: the cut $name at ($cx, $cy)';
				final corner = openCorner(cx, cy);
				if (corner == -1)
					throw BuilderError.of(at + ' is on no corner of its level: put it on a cell whose two sides, one up or down and one left or right, face lower ground', "tilemap_cut");
				if (corner == -2)
					throw BuilderError.of(at + ' is on a cell with several open corners (a cell one wide): a cut is on one corner of a level', "tilemap_cut");
				final pieces = cutPieces(cutDefs[cut], corner);
				if (pieces == null)
					throw BuilderError.of(at + ' is on the level\'s ' + CUT_CORNERS[corner] + ' corner, and cut $name has no ' + CUT_CORNERS[corner] + ': pieces',
						"tilemap_cut");
				if (pieces.length > 1 && !cutRunGoesOn(cx, cy, corner))
					throw BuilderError.of(at + ': its ' + CUT_CORNERS[corner] + ' corner is 2:1, two cells along the rim, and the cell ' + (corner == 0 || corner == 2 ? 'east' : 'west')
						+ ' of it is not the same level\'s rim (or is cut itself)', "tilemap_cut");
				final edge = edgeOfCell(cx, cy);
				if (edge == null || tiles.autotileFormat(edge) == Corner)
					throw BuilderError.of(at + ': a cut is drawn in place of its level\'s edge on its cells, so the edge is drawn by cell (cross, blob47 or connect16)'
						+ (edge != null ? ', not ' + edge + ', a corner autotile' : ''), "tilemap_cut");
			}
	}

	/** A bridge's index in the tileset (`bridgeDefs`), -1 for none. **/
	function bridgeIndexOf(name:Null<String>):Int {
		if (name == null)
			return -1;
		for (i in 0...bridgeDefs.length)
			if (bridgeDefs[i].name == name) return i;
		return -1;
	}

	/** The level a higher cell beside a cell sees there (by its index): a standing bridge's deck over the cell's ground, else the cell's level. **/
	inline function seenLevel(i:Int):Int {
		final deck = bridgeDeck[i];
		final level = levelIndex[i];
		return deck > level ? deck : level;
	}

	/**
		Which bridge cells stand, and how: a run of one bridge's cells, on ground of one level, across
		or down, with ground (no bridge, no platform) of one higher level just past both its ends, is a
		bridge at that level, its deck. Each of its cells gets the deck's level, the way it runs (0
		east-west, 1 north-south) and its first and last cell along it; a run that stands both ways
		runs east-west unless the other is longer. Every other cell -1.
	**/
	function readBridges():Void {
		final cells = width * height;
		bridgeDeck = [for (_ in 0...cells) -1];
		bridgeDir = [for (_ in 0...cells) -1];
		bridgeFrom = [for (_ in 0...cells) -1];
		bridgeTo = [for (_ in 0...cells) -1];
		if (bridgeDefs.length == 0)
			return;
		for (cy in 0...height)
			for (cx in 0...width) {
				final i = cy * width + cx;
				if (bridgeIndex[i] < 0 || bridgeDir[i] >= 0)
					continue;
				var x0 = cx;
				while (x0 > 0 && sameBridge(i, cy * width + x0 - 1))
					x0--;
				var x1 = cx;
				while (x1 < width - 1 && sameBridge(i, cy * width + x1 + 1))
					x1++;
				var y0 = cy;
				while (y0 > 0 && sameBridge(i, (y0 - 1) * width + cx))
					y0--;
				var y1 = cy;
				while (y1 < height - 1 && sameBridge(i, (y1 + 1) * width + cx))
					y1++;
				final ground = levelIndex[i];
				final across = bridgeEnds(x0 - 1, cy, x1 + 1, cy, ground);
				final down = bridgeEnds(cx, y0 - 1, cx, y1 + 1, ground);
				if (across >= 0 && (down < 0 || x1 - x0 >= y1 - y0)) {
					for (x in x0...x1 + 1) {
						final j = cy * width + x;
						if (bridgeDir[j] >= 0)
							continue;
						bridgeDeck[j] = across;
						bridgeDir[j] = 0;
						bridgeFrom[j] = x0;
						bridgeTo[j] = x1;
					}
				} else if (down >= 0) {
					for (y in y0...y1 + 1) {
						final j = y * width + cx;
						if (bridgeDir[j] >= 0)
							continue;
						bridgeDeck[j] = down;
						bridgeDir[j] = 1;
						bridgeFrom[j] = y0;
						bridgeTo[j] = y1;
					}
				}
			}
	}

	/** Whether cell `j` is of the same bridge as cell `i`, on ground of the same level. **/
	inline function sameBridge(i:Int, j:Int):Bool {
		return bridgeIndex[j] == bridgeIndex[i] && levelIndex[j] == levelIndex[i];
	}

	/** The level of the ground just past both ends of a bridge's run, when it is the same at both and higher than `ground`; else -1. **/
	function bridgeEnds(ax:Int, ay:Int, bx:Int, by:Int, ground:Int):Int {
		if (!inside(ax, ay) || !inside(bx, by))
			return -1;
		final a = ay * width + ax;
		final b = by * width + bx;
		if (bridgeIndex[a] >= 0 || bridgeIndex[b] >= 0 || platformIndex[a] >= 0 || platformIndex[b] >= 0)
			return -1;
		final level = levelIndex[a];
		return level > ground && levelIndex[b] == level ? level : -1;
	}

	/** Whether cell (x, y) is a standing bridge's, running the way `dir`, of cell `i`'s bridge and deck. **/
	inline function sameDeck(i:Int, x:Int, y:Int, dir:Int):Bool {
		final j = y * width + x;
		return inside(x, y) && bridgeDir[j] == dir && bridgeIndex[j] == bridgeIndex[i] && bridgeDeck[j] == bridgeDeck[i];
	}

	/** Every cell the levels legend marks with a bridge, as the map is read: one that stands, with its pieces for the way it runs, else a `BuilderError` (`tilemap_bridge`). **/
	function checkBridges():Void {
		if (bridgeDefs.length == 0)
			return;
		for (cy in 0...height)
			for (cx in 0...width) {
				final i = cy * width + cx;
				final b = bridgeIndex[i];
				if (b < 0)
					continue;
				final def = bridgeDefs[b];
				final at = 'tilemap $mapName: the bridge ' + def.name + ' at ($cx, $cy)';
				final dir = bridgeDir[i];
				if (dir < 0)
					throw BuilderError.of(at + ' is not between two cells of one higher level: a bridge is a run of its cells across or down, with ground of the same level, higher than theirs ('
						+ levelIndex[i] + '), just past both ends', "tilemap_bridge");
				if (dir == 0 && def.ew == null)
					throw BuilderError.of(at + ' runs east-west, and bridge ' + def.name + ' has no ew: piece', "tilemap_bridge");
				if (dir == 1 && def.ns == null)
					throw BuilderError.of(at + ' runs north-south, and bridge ' + def.name + ' has no ns: piece', "tilemap_bridge");
			}
	}

	/** The bridges read again after a level changed, every cell whose bridge changed drawn again. **/
	function refreshBridges():Void {
		if (bridgeDefs.length == 0)
			return;
		final deck = bridgeDeck;
		final dir = bridgeDir;
		final from = bridgeFrom;
		final to = bridgeTo;
		readBridges();
		for (i in 0...width * height)
			if (deck[i] != bridgeDeck[i] || dir[i] != bridgeDir[i] || from[i] != bridgeFrom[i] || to[i] != bridgeTo[i])
				touchRises(i % width, Std.int(i / width));
	}

	/**
		The piece a ramp's `top:` puts on a higher cell whose side falls on the ramp, in place of the
		level's edge there: its ends as the ramp's own (`topLeft:`, `topRight:`, `topSingle:`, the top
		where one is not given); null for a cell no ramp with a top hangs from.
	**/
	function rampTopPiece(cx:Int, cy:Int):Null<String> {
		for (ti in 0...towardNames.length) {
			final step = towardStep(towardNames[ti]);
			final dx = step.dx;
			final dy = step.dy;
			if (!inside(cx + dx, cy + dy))
				continue;
			final ramp = rampIndex[(cy + dy) * width + cx + dx];
			if (ramp < 0)
				continue;
			final def = rampDefs[ramp];
			final top = def.top;
			if (top == null || riseIndexAt(cx, cy, ti, dx, dy) < 0)
				continue;
			final px = dy != 0 ? 1 : 0;
			final py = dx != 0 ? 1 : 0;
			final before = rampUnder(cx - px, cy - py, ramp, ti, dx, dy);
			final after = rampUnder(cx + px, cy + py, ramp, ti, dx, dy);
			final end:Null<String> = before == after ? (before ? null : def.topSingle) : before ? def.topRight : def.topLeft;
			return end != null ? end : top;
		}
		return null;
	}

	/** The ramp the side of a higher cell (cx, cy) toward a direction falls on; -1 for none. **/
	function rampOfSide(cx:Int, cy:Int, toward:Int, dx:Int, dy:Int):Int {
		if (!inside(cx, cy) || !inside(cx + dx, cy + dy))
			return -1;
		final ramp = rampIndex[(cy + dy) * width + cx + dx];
		return ramp >= 0 && riseIndexAt(cx, cy, toward, dx, dy) >= 0 ? ramp : -1;
	}

	/**
		The overlays ramps put on a higher cell (cx, cy) at `level`, over its edge or its own top, into
		`out` (emptied first): on a flight's top `topOuterLeft`/`topOuterRight` where the cell beside its
		end stands lower; on a cell of the level beside a flight's top `topBesideLeft` (the flight on its
		right) / `topBesideRight` (on its left).
	**/
	function rampTopOverlaysAt(cx:Int, cy:Int, level:Int, out:Array<String>):Void {
		out.resize(0);
		for (ti in 0...towardNames.length) {
			final step = towardStep(towardNames[ti]);
			final dx = step.dx;
			final dy = step.dy;
			final px = dy != 0 ? 1 : 0;
			final py = dx != 0 ? 1 : 0;
			final own = rampOfSide(cx, cy, ti, dx, dy);
			if (own >= 0) {
				final def = rampDefs[own];
				if (def.topOuterLeft != null && !rampUnder(cx - px, cy - py, own, ti, dx, dy) && lowerThan(cx - px, cy - py, level))
					out.push(def.topOuterLeft);
				if (def.topOuterRight != null && !rampUnder(cx + px, cy + py, own, ti, dx, dy) && lowerThan(cx + px, cy + py, level))
					out.push(def.topOuterRight);
				continue;
			}
			for (side in 0...2) {
				final bx = side == 0 ? cx + px : cx - px;
				final by = side == 0 ? cy + py : cy - py;
				final ramp = rampOfSide(bx, by, ti, dx, dy);
				if (ramp < 0 || levelIndex[by * width + bx] != level)
					continue;
				final piece = side == 0 ? rampDefs[ramp].topBesideLeft : rampDefs[ramp].topBesideRight;
				if (piece != null)
					out.push(piece);
			}
		}
	}

	/** Whether the side of a higher cell (cx, cy) toward a direction falls on a cell of the ramp `ramp`. **/
	function rampUnder(cx:Int, cy:Int, ramp:Int, toward:Int, dx:Int, dy:Int):Bool {
		return inside(cx + dx, cy + dy) && rampIndex[(cy + dy) * width + cx + dx] == ramp && riseIndexAt(cx, cy, toward, dx, dy) >= 0;
	}

	/**
		How many cells past its anchor's a layer's entry draws, the furthest of any side: its
		footprint about its anchor, and its image, drawn from the footprint's top-left.
	**/
	function reachOf(e:LayerEntry):Int {
		final w = e.cell != null && e.cell.width != null ? e.cell.width : 1;
		final h = e.cell != null && e.cell.height != null ? e.cell.height : 1;
		var reach = e.anchorX;
		inline function atLeast(cells:Int)
			if (cells > reach) reach = cells;
		atLeast(w - 1 - e.anchorX);
		atLeast(e.anchorY);
		atLeast(h - 1 - e.anchorY);
		// off the square grid a frame's reach is in pixels, in `marginOffGrid`
		if (grid.kind != Orthogonal)
			return reach;
		// what the tile draws, placed in its frame
		for (frame in e.frames) {
			final f = frame.tile;
			atLeast(e.anchorX - Math.floor(f.dx / tileSize));
			atLeast(Math.ceil((f.dx + f.width) / tileSize) - 1 - e.anchorX);
			atLeast(e.anchorY - Math.floor(f.dy / tileSize));
			atLeast(Math.ceil((f.dy + f.height) / tileSize) - 1 - e.anchorY);
		}
		return reach;
	}

	/**
		How far past a chunk's cells what it draws may reach, in pixels, on the isometric and hex
		grids: a frame stands on its cell and may be taller and wider than it, an object of several
		cells reaches past its anchor, a raised cell is drawn higher, and the tileset's `tileOffset`
		moves them all. Generous: a chunk shown a little early costs nothing drawn.
	**/
	function marginOffGrid():Int {
		var frame = 0.0;
		inline function atLeast(f:MapFrame) {
			if (f.width > frame) frame = f.width;
			if (f.height > frame) frame = f.height;
		}
		for (entries in layerEntries)
			for (e in entries)
				for (f in e.frames)
					atLeast(f);
		for (frames in terrainFrames)
			if (frames != null)
				for (f in frames)
					atLeast(f);
		final cell = grid.tileWidth > grid.tileHeight ? grid.tileWidth : grid.tileHeight;
		final offset = Math.abs(grid.offsetX) + Math.abs(grid.offsetY);
		return Math.ceil((2 + objectReach) * cell + frame + offset + liftMargin());
	}

	/** How high the highest level a map may have lifts a cell (none on the square grid). **/
	function liftMargin():Float {
		if (lift == 0 || def.levels.length == 0)
			return 0;
		// levels are 0 to 9 or the legend's: the highest one a map may be given
		var highest = 9;
		for (_ => level in def.levelLegend)
			if (level > highest) highest = level;
		return highest * lift;
	}

	/** How far up a cell is drawn: its level times `lift` off the square grid, 0 on it. **/
	public function liftAt(cx:Int, cy:Int):Float {
		return lift == 0 || !inside(cx, cy) ? 0 : levelIndex[cy * width + cx] * lift;
	}

	/**
		The rises worked out once a source: the sides they face, which rise a cell takes for every
		side, terrain, platform and number of levels (as `riseFor` says; a number of levels above
		every rise's takes `rise any`, as the next one past them does), and room for the runs.
	**/
	function readRises():Void {
		towardNames = [];
		var highest = 0;
		for (r in tileset.rises) {
			if (!towardNames.contains(r.toward)) towardNames.push(r.toward);
			if (r.rise > highest) highest = r.rise;
		}
		riseLevels = highest + 2;
		riseTable = [];
		for (toward in towardNames)
			for (t in -1...tileset.terrains.length)
				for (p in -1...platformNames.length)
					for (levels in 0...riseLevels)
						riseTable.push(levels == 0 ? -1 : riseFor(tileset, levels, toward, t >= 0 ? tileset.terrains[t].name : null,
							p >= 0 ? platformNames[p] : null));
		runStride = width > height ? width : height;
		final runs = towardNames.length * runStride;
		runVersion = [for (_ in 0...runs) -1];
		runIndex = [for (_ in 0...runs) -1];
		runStart = [for (_ in 0...runs) 0];
		runEnd = [for (_ in 0...runs) 0];
		rowsVersion++;
	}

	/** The map's passes made again for the source's terrains and layers, in the order they are drawn. **/
	function makePasses():Void {
		for (p in passes)
			p.remove();
		final layers = def.layers.length;
		edgePass = tileset.terrains.length;
		sidePass = edgePass + 1;
		underPass = sidePass + 1;
		overPass = underPass + layers;
		topPass = overPass + layers;
		passes = [];
		halfRowHolder = null;
		for (i in 0...topPass + layers)
			passes.push(new h2d.Object(i < overPass ? ground : (i < topPass ? overLayer : topLayer)));
	}

	/** A chunk's part of a pass, made as it first draws there, shown as the chunk is. **/
	function partOf(c:Chunk, pass:Int):h2d.Object {
		var part = c.parts[pass];
		if (part == null) {
			if (grid.kind == Orthogonal) {
				part = new h2d.Object(passes[pass]);
			} else {
				// a frame taller or wider than its cell reaches into the chunks around it, so a
				// pass's parts are kept in the chunks' order, back to front, whichever is drawn first
				part = new h2d.Object();
				final into = passes[pass];
				var at = 0;
				for (other in chunks)
					if (other.index < c.index && other.parts[pass] != null) at++;
				into.addChildAt(part, at);
			}
			part.visible = c.shown;
			c.parts[pass] = part;
		}
		return part;
	}

	/**
		A chunk's part of a pass for the half row `key` stands for (`halfRowKey`), made as it first draws
		there: in `halfRowHolder`, among every chunk's by key, so the half rows are drawn in the map's order.
	**/
	function halfRowPart(c:Chunk, pass:Int, key:Int):h2d.Object {
		for (p in c.halfRows)
			if (p.key == key)
				return p;
		var into = halfRowHolder;
		if (into == null || into.parent != passes[pass]) {
			into = new h2d.Object(passes[pass]);
			halfRowHolder = into;
		}
		// its children are the parts, by key: the first with a greater key found by halving
		var lo = 0, hi = into.numChildren;
		while (lo < hi) {
			final mid = (lo + hi) >> 1;
			if ((cast into.getChildAt(mid) : HalfRowPart).key > key)
				hi = mid;
			else
				lo = mid + 1;
		}
		final part = new HalfRowPart(key);
		into.addChildAt(part, lo);
		part.visible = c.shown;
		c.halfRows.push(part);
		return part;
	}

	/** Where a chunk's row of cells (`cy`; `half` 1 the pushed columns of a flat hex's row) is drawn among every chunk's. **/
	inline function halfRowKey(c:Chunk, cy:Int, half:Int):Int {
		return (cy * 2 + half) * chunkCols + Std.int(c.rect.x0 / chunkSize);
	}

	/** Changes the size of a chunk, in cells; the map is drawn again in the new ones as they are in view. **/
	public function setChunkSize(cells:Int):Void {
		if (cells <= 0)
			throw BuilderError.of('tilemap $mapName: a chunk is 1 cell or more a side, got $cells', "tilemap_chunk");
		chunkSize = cells;
		makeChunks();
	}

	/** New chunks, every one dirty: drawn as it is next in view, its cells worked out as they are asked. **/
	function makeChunks():Void {
		for (c in chunks)
			clearChunk(c);
		chunkCols = Std.int((width + chunkSize - 1) / chunkSize);
		chunkRows = Std.int((height + chunkSize - 1) / chunkSize);
		chunks = [];
		for (row in 0...chunkRows)
			for (col in 0...chunkCols) {
				final x0 = col * chunkSize;
				final y0 = row * chunkSize;
				chunks.push(new Chunk({
					x0: x0,
					y0: y0,
					x1: x0 + chunkSize < width ? x0 + chunkSize : width,
					y1: y0 + chunkSize < height ? y0 + chunkSize : height,
				}, passes.length));
				chunks[chunks.length - 1].index = chunks.length - 1;
			}
		shownAll = true;
		shownChunks.resize(0);
		changed = true;
	}

	/** Everything a chunk drew taken off the map: its parts of the passes and its objects. **/
	static function clearChunk(c:Chunk):Void {
		for (i in 0...c.parts.length) {
			final part = c.parts[i];
			if (part != null) {
				part.remove();
				c.parts[i] = null;
			}
		}
		// emptied in place: a chunk is cleared at every redraw, and keeps its arrays
		for (p in c.halfRows)
			p.remove();
		c.halfRows.resize(0);
		for (o in c.objects)
			o.remove();
		c.objects.resize(0);
		c.animated.resize(0);
	}

	/** The decor of the map's file, built by the builder: replaces the decor there was, not the actors. **/
	public function setDecor(objects:Array<h2d.Object>):Void {
		for (o in decor)
			o.remove();
		decor = objects.copy();
		for (o in decor)
			actors.add(o, 0);
	}

	// ===================== The game's side =====================

	public function addActor(actor:h2d.Object):Void {
		actors.add(actor, 0);
	}

	public function removeActor(actor:h2d.Object):Void {
		if (actor.parent == actors)
			actor.remove();
		setActorLevel(actor, null);
	}

	/**
		The level an actor stands on, for the bridges (null: none, the default): on a bridge whose deck
		is no higher it is drawn over the bridge, walking on it; an actor with no level or a lower one is
		sorted by its feet and passes under a bridge, hidden by it (a boat on the river). Nothing else
		reads it; give it again as the actor goes up or down.
	**/
	public function setActorLevel(actor:h2d.Object, level:Null<Int>):Void {
		final had = actorLevels.exists(actor);
		if (level == null) {
			if (had) {
				actorLevels.remove(actor);
				actorLevelCount--;
			}
			return;
		}
		if (!had)
			actorLevelCount++;
		actorLevels.set(actor, level);
	}

	/** The level `setActorLevel` gave an actor, or null. **/
	public function actorLevel(actor:h2d.Object):Null<Int> {
		return actorLevels.get(actor);
	}

	/**
		The part of the map in view, in its own pixels: chunks outside it are not drawn until the
		view reaches them. For a game with a camera, every frame the camera moves. `cullNone()`
		forgets the view; the scene's is used again with `cullToScene = true` after it.
	**/
	public function cull(x:Float, y:Float, w:Float, h:Float):Void {
		var r = cullRect;
		if (r == null) {
			r = {x: x, y: y, w: w, h: h};
			cullRect = r;
		} else {
			r.x = x;
			r.y = y;
			r.w = w;
			r.h = h;
		}
		applyCulling();
	}

	/** Every chunk in view, whatever the scene shows, until `cull` says a view or `cullToScene` is set again. **/
	public function cullNone():Void {
		cullRect = null;
		cullToScene = false;
		applyCulling();
	}

	/** Whether a chunk (by its column and row of chunks) is drawn, after culling. **/
	public function isChunkVisible(col:Int, row:Int):Bool {
		return chunks[row * chunkCols + col].shown;
	}

	/** The cell a point of the map is in (pixels, in the map's own coordinates), as its grid lays the cells. **/
	public function toCell(x:Float, y:Float):h2d.col.IPoint {
		if (lift == 0 || def.levels.length == 0)
			return grid.toCell(x, y);
		// A cell drawn lifted is under the point where its top or its side is: of the cells whose
		// column reaches the point, the one in front (the lowest middle on screen), the higher top
		// on a tie. Looked for at every level a cell of the map may stand on.
		final highest = Math.ceil(liftMargin() / lift);
		var best:Null<h2d.col.IPoint> = null;
		var bestY = Math.NEGATIVE_INFINITY;
		for (level in 0...highest + 1) {
			final c = grid.toCell(x, y + level * lift);
			if (!inside(c.x, c.y) || levelIndex[c.y * width + c.x] < level)
				continue;
			final y0 = grid.pixelY(c.x, c.y);
			if (y0 > bestY || (y0 == bestY && best != null && levelIndex[c.y * width + c.x] > levelIndex[best.y * width + best.x])) {
				best = c;
				bestY = y0;
			}
		}
		return best != null ? best : grid.toCell(x, y);
	}

	/** A cell's top-left corner, in pixels: its box's, a diamond's or a hex's on those grids (`TileGrid.toPixel`). **/
	public function toPixel(cx:Int, cy:Int):h2d.col.Point {
		return grid.toPixel(cx, cy);
	}

	/** The middle of a cell, in pixels: where an actor standing on it has its feet (`TileGrid.center`). **/
	public function centerOf(cx:Int, cy:Int):h2d.col.Point {
		return grid.center(cx, cy);
	}

	public function inside(cx:Int, cy:Int):Bool {
		return cx >= 0 && cy >= 0 && cx < width && cy < height;
	}

	/**
		The cell's ground terrain's name, as its row says, or null for `none` (a cell of overlays alone
		too) and outside the map. On a raised level's rim a terrain with `rim:` is drawn as another:
		`drawnTerrainAt` says which.
	**/
	public function terrainAt(cx:Int, cy:Int):Null<String> {
		if (!inside(cx, cy))
			return null;
		final i = writtenGround[cy * width + cx];
		return i < 0 ? null : tileset.terrains[i].name;
	}

	/**
		The ground terrain a cell is drawn as: `terrainAt`'s, but on a raised level's rim, where a
		terrain with `rim: t` is `t` (its tiles, its level's edge and sides, its metadata and collision).
		Null for `none` and outside the map.
	**/
	public function drawnTerrainAt(cx:Int, cy:Int):Null<String> {
		if (!inside(cx, cy))
			return null;
		final i = terrainIndex[cy * width + cx];
		return i < 0 ? null : tileset.terrains[i].name;
	}

	/** Whether a cell is on the rim of its level: raised, of the ground (no platform, no ramp), with a cell (of 8, a hex's 6) not as high, the map's edge counted so. **/
	public function onLevelRim(cx:Int, cy:Int):Bool {
		if (!inside(cx, cy))
			return false;
		final i = cy * width + cx;
		final level = levelIndex[i];
		if (level <= 0 || platformIndex[i] >= 0 || (rampIndex.length > 0 && rampIndex[i] >= 0))
			return false;
		if (grid.kind == Hex) {
			for (d in 0...6)
				if (!filledAt(grid.neighbourX(cx, cy, d), grid.neighbourY(cx, cy, d), level)) return true;
		} else
			for (dy in -1...2)
				for (dx in -1...2)
					if (!filledAt(cx + dx, cy + dy, level)) return true;
		return false;
	}

	/** Whether a cell counts as filled for the outline of `level`, as `levelMask` says it: the ground at that level or above, or a ramp up to it. **/
	function filledAt(cx:Int, cy:Int, level:Int):Bool {
		if (!inside(cx, cy))
			return false;
		final i = cy * width + cx;
		return (levelIndex[i] >= level && platformIndex[i] < 0) || (rampIndex.length > 0 && rampIndex[i] >= 0 && rampTopAt(cx, cy) >= level);
	}

	/** The ground a cell is drawn as (`terrainIndex`): its written one, or that one's `rim:` on a rim. **/
	function groundDrawnAt(cx:Int, cy:Int):Int {
		final w = writtenGround[cy * width + cx];
		if (!anyRim || w < 0)
			return w;
		final r = rimGround[w];
		return r >= 0 && onLevelRim(cx, cy) ? r : w;
	}

	/** The cells around one (and it) drawn again as `groundDrawnAt` says, after a level changed: a rim moved. **/
	function refreshRimGround(x0:Int, y0:Int, x1:Int, y1:Int):Void {
		if (!anyRim)
			return;
		for (cy in (y0 > 0 ? y0 : 0)...(y1 < height ? y1 : height))
			for (cx in (x0 > 0 ? x0 : 0)...(x1 < width ? x1 : width))
				terrainIndex[cy * width + cx] = groundDrawnAt(cx, cy);
	}

	/** The overlays on a cell (`over: true` terrains, `"=": water + boardwalk`), in the order they are drawn, bottom first; empty for none and outside the map. **/
	public function overlaysAt(cx:Int, cy:Int):Array<String> {
		if (!inside(cx, cy))
			return [];
		final bits = overlayBits[cy * width + cx];
		return bits == 0 ? [] : [for (i in 0...tileset.terrains.length) if ((overlayBitOf[i] & bits) != 0) tileset.terrains[i].name];
	}

	/** 0 where the map has no levels. **/
	public function levelAt(cx:Int, cy:Int):Int {
		return inside(cx, cy) ? levelIndex[cy * width + cx] : 0;
	}

	/** The platform a cell is of (the tileset's `platform name { … }`, where the map's levels legend says one), or null: the ground, at its level. **/
	public function platformAt(cx:Int, cy:Int):Null<String> {
		if (!inside(cx, cy))
			return null;
		final p = platformIndex[cy * width + cx];
		return p < 0 ? null : platformNames[p];
	}

	/** The level a character of the levels rows stands for: a digit is itself, any other is in the legend. **/
	public static function levelOf(legend:Map<String, Int>, c:String):Int {
		final named = legend.get(c);
		if (named != null)
			return named;
		final code = c.charCodeAt(0);
		return code == null || code < "0".code || code > "9".code ? 0 : code - "0".code;
	}

	/** The name of the cell a layer has there (an object's, over every cell it covers), or null. **/
	public function cellAt(layer:String, cx:Int, cy:Int):Null<String> {
		final li = layerIndex(layer);
		if (li < 0 || !inside(cx, cy))
			return null;
		final anchor = covers[li][cy * width + cx];
		return anchor < 0 ? null : entryAt(li, anchor).name;
	}

	/**
		What a layer has at a cell, with where it is: its name, the anchor cell the layer's character
		is at (where `setCell` changes it), and the cells it covers. Null where the layer has nothing.
	**/
	public function objectAt(layer:String, cx:Int, cy:Int):Null<TilemapObject> {
		final li = layerIndex(layer);
		if (li < 0 || !inside(cx, cy))
			return null;
		final anchor = covers[li][cy * width + cx];
		if (anchor < 0)
			return null;
		final ax = anchor % width;
		final ay = Std.int(anchor / width);
		final entry = entryAt(li, anchor);
		final r = footprintOf(entry.cell, ax, ay);
		return {name: entry.name, anchorX: ax, anchorY: ay, x: r.x0, y: r.y0, width: r.x1 - r.x0, height: r.y1 - r.y0, turn: turnWords(entry.turn)};
	}

	/**
		The name of the cell a layer on corners (`on: corners`) has at a corner, or null: (x, y) is the
		top-left corner of cell (x, y), from 0 to the map's width and height. Null for a layer on cells.
	**/
	public function cornerCellAt(layer:String, x:Int, y:Int):Null<String> {
		final li = layerIndex(layer);
		final corners = li < 0 ? null : cornerCell[li];
		if (corners == null || x < 0 || y < 0 || x > width || y > height)
			return null;
		final e = corners[y * (width + 1) + x];
		return e < 0 ? null : layerEntries[li][e].name;
	}

	/**
		Changes a layer on corners at a corner to the cell `char` stands for in its legend (`" "` for
		none): (x, y) the top-left corner of cell (x, y), from 0 to the map's width and height. Its piece
		and those of the corners beside it are drawn again (see `redraw`). `BuilderError`s: no such layer,
		or one on cells (`tilemap_layer`), a corner outside the map (`tilemap_outside`), a character not
		in its legend (`tilemap_legend`).
	**/
	public function setCornerCell(layer:String, x:Int, y:Int, char:String):Void {
		final li = layerIndex(layer);
		if (li < 0)
			throw BuilderError.of('tilemap $mapName has no layer $layer', "tilemap_layer");
		final corners = cornerCell[li];
		if (corners == null)
			throw BuilderError.of('tilemap $mapName: layer $layer is on cells: setCell(layer, x, y, char) changes it', "tilemap_layer");
		if (x < 0 || y < 0 || x > width || y > height)
			throw BuilderError.of('tilemap $mapName: corner $x, $y is outside the map (its corners are 0 to $width, 0 to $height)', "tilemap_outside");
		final e:Int = char == " " ? -1 : (layerEntryOf[li].exists(char) ? layerEntryOf[li].get(char) : -2);
		if (e == -2)
			throw BuilderError.of('tilemap $mapName: "$char" is not in the legend of layer $layer', "tilemap_legend");
		final l = def.layers[li];
		l.rows[y] = replaceAt(l.rows[y], x, char);
		corners[y * (width + 1) + x] = e;
		// the corner's chunk and those of the corners beside it (each chunk owns its cells' top-left corners)
		touch(x, y, 1);
	}

	/**
		The rise of a side drawn over the cell, or 0; on a lifted map (isometric and hex) a raised
		cell's own side, the most levels it drops. A side a layer's cell is drawn in place of (`draw:
		side`) is the cell's all the same: the levels are as they were, only what is drawn changed
		(its metadata is under the cell's, which wins). Worked out for the cell's chunk if it changed;
		nothing is drawn.
	**/
	public function sideAt(cx:Int, cy:Int):Int {
		if (!inside(cx, cy))
			return 0;
		resolveCellsChunk(cx, cy);
		return sides[cy * width + cx];
	}

	/**
		The cell's metadata: its terrain's, its overlays', a side's over it, then each layer's cell there (an object's
		on every cell it covers), a later one winning; read as settings are (`getBoolOrDefault`,
		`getIntOrDefault`, `getFloatOrDefault`, `getStringOrDefault`, `has`, `keys`). Empty outside the
		map. Worked out for the cell's chunk if it changed; nothing is drawn.
	**/
	public function metadataAt(cx:Int, cy:Int):BuilderResolvedSettings {
		if (!inside(cx, cy))
			return NO_METADATA;
		resolveCellsChunk(cx, cy);
		return metadata[cy * width + cx];
	}

	/**
		The ramp drawn over a cell (a levels legend's `"/": ramp stairs` and the cells of the side it
		stands in for), or null: its name, the level of its own cell (`low`) and of the higher cell it
		climbs to (`high`), the direction the side faces from the higher cell (`toward`: down means the
		ramp goes down toward the bottom of the map), and its own cell. Worked out for the cell's chunk
		if it changed; nothing is drawn.
	**/
	public function rampAt(cx:Int, cy:Int):Null<TilemapRamp> {
		if (!inside(cx, cy) || rampDefs.length == 0)
			return null;
		resolveCellsChunk(cx, cy);
		final i = cy * width + cx;
		final r = rampCover[i];
		if (r < 0)
			return null;
		final from = rampFrom[i];
		return {
			name: rampDefs[r].name,
			low: levelIndex[from],
			high: rampHigh[i],
			toward: towardNames[rampToward[i]],
			x: from % width,
			y: Std.int(from / width)
		};
	}

	/**
		The bridge over a cell (a levels legend's `"=": bridge planks` on a run of lower cells between
		two cells of one higher level), or null: its name, its deck's level and the ground's under it,
		the way it runs (`ew`, `ns`) and its first and last cell along that way. The cells below an
		east-west bridge that its `under:` is drawn over are not the bridge's. Read from the levels as
		they are; nothing is drawn.
	**/
	public function bridgeAt(cx:Int, cy:Int):Null<TilemapBridge> {
		if (!inside(cx, cy) || bridgeDefs.length == 0)
			return null;
		final i = cy * width + cx;
		final dir = bridgeDir[i];
		if (dir < 0)
			return null;
		return {
			name: bridgeDefs[bridgeIndex[i]].name,
			deck: bridgeDeck[i],
			ground: levelIndex[i],
			runs: dir == 0 ? "ew" : "ns",
			from: bridgeFrom[i],
			to: bridgeTo[i]
		};
	}

	/**
		How a cell collides, from the tileset's `collide:`: its terrain's (or its terrain's autotile
		piece's, `collide { }` by index), its overlays', a side's, ramp's or bridge's over it (a rise's
		piece's, `collide { left: … }`), then each layer's cell there (a cell drawn by an autotile: its
		piece's), a later one winning, as `metadataAt` merges; null for none (nothing gives one, or the
		last says `none`). An object of several cells has its shape in its whole footprint, the outline
		in the map's pixels. A bridge's counts for a `level` as high as its deck or with no level given;
		a lower one is under it and takes the ground's (a boat on the river). On a lifted map a raised
		cell's side is on the cell itself, so its rise's shape is for a `level` below the cell's (a
		walker on its top stands on it; with no level given, too). A cut's face under a bottom corner
		is the slanted band it draws (`from` "cut name"), the rest of its cells open. Worked out for
		the cell's chunk if it changed; nothing is drawn. A layer on corners: `collisionAtCorner`.
	**/
	public function collisionAt(cx:Int, cy:Int, ?level:Int):Null<TilemapCollision> {
		final wall = anyRiseCollide && cutDefs.length > 0 && inside(cx, cy) && findSlant(cx, cy) > 0 && slantCorner >= 2;
		final shape = shapeAt(cx, cy, level, wall ? CUT_WALL : CUT_NONE);
		if (shape == null)
			return null;
		if (shapeKind == 5) {
			final points = cutWallOutline(cx, cy);
			return points.length == 0 ? null : {shape: "poly", side: null, points: points, from: shapeFrom()};
		}
		return collisionOf(shape, shapeFrom());
	}

	/**
		How a corner collides, of a layer on corners (`on: corners`): its cell's `collide:`, or for a
		cell drawn by an autotile its piece's there (`collide { }` in the autotile, by the connect16
		index the drawing picks), the last layer winning; null for none. (x, y) is the top-left corner
		of cell (x, y), from 0 to the map's width and height; the shape is in a cell-sized square
		centred on the corner, as the piece is drawn across it (a fence post and its rails).
	**/
	public function collisionAtCorner(x:Int, y:Int):Null<TilemapCollision> {
		final shape = cornerShapeAt(x, y);
		return shape == null ? null : collisionOf(shape, shapeFrom());
	}

	/** A shape's outline in its box (`shapeBoxX` …), as `collisionAt` says it. **/
	function collisionOf(shape:TileCollide, from:String):Null<TilemapCollision> {
		final square = grid.kind == Orthogonal;
		final x0 = shapeBoxX;
		final y0 = shapeBoxY;
		final w = shapeBoxW;
		final h = shapeBoxH;
		// the whole box: made only for the shapes that are it
		inline function cellOutline():Array<Float>
			return square ? [x0, y0, x0 + w, y0, x0 + w, y0 + h, x0, y0 + h] : [];
		return switch shape {
			case CollideNone: null;
			case CollideFull: {shape: "full", side: null, points: cellOutline(), from: from};
			case CollideOneWay(side, inset):
				// from its surface, `inset` in from its side, to the far side of the box
				final points:Array<Float> = !square ? [] : switch side {
					case 0: [x0, y0 + inset, x0 + w, y0 + inset, x0 + w, y0 + h, x0, y0 + h];
					case 1: [x0, y0, x0 + w - inset, y0, x0 + w - inset, y0 + h, x0, y0 + h];
					case 2: [x0, y0, x0 + w, y0, x0 + w, y0 + h - inset, x0, y0 + h - inset];
					default: [x0 + inset, y0, x0 + w, y0, x0 + w, y0 + h, x0 + inset, y0 + h];
				};
				{shape: "oneway", side: COLLIDE_SIDES[side], points: points, from: from};
			case CollideHalf(side):
				final points:Array<Float> = !square ? [] : switch side {
					case 0: [x0, y0, x0 + w, y0, x0 + w, y0 + h / 2, x0, y0 + h / 2];
					case 1: [x0 + w / 2, y0, x0 + w, y0, x0 + w, y0 + h, x0 + w / 2, y0 + h];
					case 2: [x0, y0 + h / 2, x0 + w, y0 + h / 2, x0 + w, y0 + h, x0, y0 + h];
					default: [x0, y0, x0 + w / 2, y0, x0 + w / 2, y0 + h, x0, y0 + h];
				};
				{shape: "half", side: COLLIDE_SIDES[side], points: points, from: from};
			case CollideSlope(corner):
				final points:Array<Float> = !square ? [] : switch corner {
					case 0: [x0, y0, x0 + w, y0, x0, y0 + h];
					case 1: [x0, y0, x0 + w, y0, x0 + w, y0 + h];
					case 2: [x0 + w, y0, x0 + w, y0 + h, x0, y0 + h];
					default: [x0, y0, x0 + w, y0 + h, x0, y0 + h];
				};
				{shape: "slope", side: COLLIDE_CORNERS[corner], points: points, from: from};
			case CollidePoly(local):
				final points:Array<Float> = !square ? [] : [for (k in 0...local.length) local[k] + (k % 2 == 0 ? x0 : y0)];
				{shape: "poly", side: null, points: points, from: from};
		};
	}

	/**
		Whether a point of the map (its pixels) is in a shape (`collisionAt`, `collisionAtCorner`): a
		`full` cell's anywhere, a `half`'s, `slope`'s or `poly`'s inside its outline; never in a
		`oneway` (it blocks only what comes in through its side: read it with `collisionAt`), nor outside
		the map. The point's cell, then the corner whose square it is in. `level` as for `collisionAt`;
		in a cut's cells the slant decides: the band of its face is solid where its rise collides, the
		ground a top corner cut off is open (`levelAtPoint` its level). Off the square grid a cell is
		full or not. Allocates nothing.
	**/
	public function solidAt(x:Float, y:Float, ?level:Int):Bool {
		grid.toCell(x, y, feetCell);
		final cx = feetCell.x;
		final cy = feetCell.y;
		final cut = anyRiseCollide && cutDefs.length > 0 && inside(cx, cy) ? cutRegion(x, y, cx, cy) : CUT_NONE;
		final shape = shapeAt(cx, cy, level, cut);
		if (shape != null && inShape(shape, x, y))
			return true;
		if (anyCornerCollide) {
			// the nearest corner: on the isometric grid by the diamonds' own axes, as `toCell` reads them
			final iso = grid.kind == Isometric;
			final u = iso ? x / grid.columnStep : 0.0, v = iso ? y / grid.rowStep : 0.0;
			final gx = iso ? (v + u) / 2 : x / grid.tileWidth, gy = iso ? (v - u) / 2 : y / grid.tileHeight;
			final shape = cornerShapeAt(Math.floor(gx + 0.5), Math.floor(gy + 0.5));
			if (shape != null && inShape(shape, x, y))
				return true;
		}
		return false;
	}

	/**
		The level a point of the map (its pixels) is at: its cell's (`levelAt`), but in the triangle a
		top corner's cut takes off its cell, the level of the ground below it there. 0 outside the map.
	**/
	public function levelAtPoint(x:Float, y:Float):Int {
		grid.toCell(x, y, feetCell);
		final cx = feetCell.x;
		final cy = feetCell.y;
		if (!inside(cx, cy))
			return 0;
		if (cutDefs.length > 0 && findSlant(cx, cy) == 1 && slantCorner < 2 && y < slantLine(x))
			return seenLevel((cy - 1) * width + cx);
		return levelIndex[cy * width + cx];
	}

	/** Whether a point is in a shape in its box (`shapeBoxX` …). **/
	function inShape(shape:TileCollide, x:Float, y:Float):Bool {
		// off the square grid the box is no cell's: a cell is full or not, every point of it, and a
		// shape in the square's terms (the parser refuses one there) is a full cell
		if (grid.kind != Orthogonal)
			return switch shape {
				case CollideNone | CollideOneWay(_, _): false;
				default: true;
			};
		final u = (x - shapeBoxX) / shapeBoxW;
		final v = (y - shapeBoxY) / shapeBoxH;
		return switch shape {
			case CollideNone | CollideOneWay(_, _): false;
			case CollideFull: u >= 0 && u < 1 && v >= 0 && v < 1;
			case CollideHalf(side): switch side {
					case 0: v < 0.5;
					case 1: u >= 0.5;
					case 2: v >= 0.5;
					default: u < 0.5;
				}
			case CollideSlope(corner): switch corner {
					case 0: u + v < 1;
					case 1: v < u;
					case 2: u + v > 1;
					default: v > u;
				}
			case CollidePoly(points): insidePolygon(points, x - shapeBoxX, y - shapeBoxY);
		};
	}

	// how a cut decides a point of its cells (`cutRegion`): nothing of it, the band of a bottom
	// corner's face, the ground cut off (open: no side's shape, a top corner's at the level below)
	static inline final CUT_NONE = 0;
	static inline final CUT_WALL = 1;
	static inline final CUT_OPEN = 2;
	// a cut's slant is half a pixel out toward its corner, as it is drawn
	static inline final CUT_NUDGE = 0.5;

	/**
		Whether a cell is a cut's (its corner's piece: 1) or under a bottom corner's cut, in the reach
		of the face drawn there (2); 0 for neither. The slant's fields set (`slantCorner` …).
	**/
	function findSlant(cx:Int, cy:Int):Int {
		var v = cutPieceAt(cx, cy);
		var row = cy;
		if (v < 0) {
			final level = levelIndex[cy * width + cx];
			for (k in 1...maxSpan() + 1) {
				if (!inside(cx, cy - k))
					break;
				if (levelIndex[(cy - k) * width + cx] <= level)
					continue;
				final p = cutPieceAt(cx, cy - k);
				if (p >= 0 && Std.int(p / CUT_RUN) % 4 >= 2) {
					v = p;
					row = cy - k;
				}
				break;
			}
			if (v < 0)
				return 0;
		}
		final at = Std.int(v / CUT_RUN);
		slantCorner = at % 4;
		slantCut = Std.int(at / 4);
		slantRun = cutRunOf(at);
		slantLeft = (cx - v % CUT_RUN) * grid.tileWidth;
		slantRow = row;
		slantFace = -1;
		slantBand = 0;
		if (slantCorner >= 2 && inside(cx, row + 1)) {
			resolveCellsChunk(cx, row + 1);
			final f = (row + 1) * width + cx;
			final r = sideRises[f];
			if (r >= 0 && r < tileset.rises.length) {
				slantFace = f;
				slantBand = tileset.rises[r].span * grid.tileHeight;
			}
		}
		if (row == cy)
			return 1;
		return slantFace >= 0 && (cy - row) * grid.tileHeight <= slantBand ? 2 : 0;
	}

	/** The y of the slant `findSlant` found, at x (the map's pixels). **/
	function slantLine(x:Float):Float {
		final th = grid.tileHeight;
		final d = (x - slantLeft) * th / (slantRun * grid.tileWidth);
		return switch slantCorner {
			case 0: (slantRow + 1) * th - CUT_NUDGE - d;
			case 1: slantRow * th - CUT_NUDGE + d;
			case 2: slantRow * th + CUT_NUDGE + d;
			default: (slantRow + 1) * th + CUT_NUDGE - d;
		};
	}

	/** How a cut decides a point (x, y) of cell (cx, cy): `CUT_NONE`, `CUT_WALL` or `CUT_OPEN`. **/
	function cutRegion(x:Float, y:Float, cx:Int, cy:Int):Int {
		final found = findSlant(cx, cy);
		if (found == 0)
			return CUT_NONE;
		final line = slantLine(x);
		if (slantCorner < 2)
			return y < line ? CUT_OPEN : CUT_NONE;
		if (found == 1)
			return y > line ? (slantFace >= 0 ? CUT_WALL : CUT_OPEN) : CUT_NONE;
		return y < line + slantBand ? CUT_WALL : CUT_OPEN;
	}

	/** The part of cell (cx, cy) a bottom corner's face covers (`findSlant` found it): the cell's square between the slant and the face's foot. **/
	function cutWallOutline(cx:Int, cy:Int):Array<Float> {
		final x0:Float = cx * grid.tileWidth;
		final y0:Float = cy * grid.tileHeight;
		final x1 = x0 + grid.tileWidth;
		final y1 = y0 + grid.tileHeight;
		final square = clipSquare;
		square[0] = x0;
		square[1] = y0;
		square[2] = x1;
		square[3] = y0;
		square[4] = x1;
		square[5] = y1;
		square[6] = x0;
		square[7] = y1;
		// the outline handed out is the caller's own; the square and the first clip are kept
		return clipBySlant(clipBySlant(square, 0, true, clipHalf), slantBand, false, []);
	}

	/** A polygon clipped to the points below the slant moved down `offset` (`below`), or above it, into `out` (emptied first; not `points` itself). **/
	function clipBySlant(points:Array<Float>, offset:Float, below:Bool, out:Array<Float>):Array<Float> {
		out.resize(0);
		final n = points.length >> 1;
		inline function side(x:Float, y:Float):Float
			return (y - slantLine(x) - offset) * (below ? 1 : -1);
		for (k in 0...n) {
			final ax = points[k * 2], ay = points[k * 2 + 1];
			final j = (k + 1) % n;
			final bx = points[j * 2], by = points[j * 2 + 1];
			final fa = side(ax, ay);
			final fb = side(bx, by);
			if (fa >= 0) {
				out.push(ax);
				out.push(ay);
			}
			if ((fa >= 0) != (fb >= 0)) {
				final t = fa / (fa - fb);
				out.push(ax + (bx - ax) * t);
				out.push(ay + (by - ay) * t);
			}
		}
		return out;
	}

	static final COLLIDE_SIDES = ["top", "right", "bottom", "left"];
	static final COLLIDE_CORNERS = ["nw", "ne", "se", "sw"];

	/** Whether a point is inside a polygon (x, y in turn), by the even-odd rule. **/
	static function insidePolygon(points:Array<Float>, x:Float, y:Float):Bool {
		var inside = false;
		final n = points.length >> 1;
		var j = n - 1;
		for (k in 0...n) {
			final xi = points[k * 2], yi = points[k * 2 + 1];
			final xj = points[j * 2], yj = points[j * 2 + 1];
			if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi)
				inside = !inside;
			j = k;
		}
		return inside;
	}

	/**
		The shape a cell takes (`collisionAt`), noting what gave it in `shapeKind`, `shapeSource` and
		`shapePiece` and the box it is in (`shapeBoxX` …); null outside the map and where nothing gives
		one. `cut`: a cut's wall there (`CUT_WALL`) in place of the side's, none of the side's
		(`CUT_OPEN`), or as the cell is (`CUT_NONE`).
	**/
	function shapeAt(cx:Int, cy:Int, level:Null<Int>, cut:Int = CUT_NONE):Null<TileCollide> {
		shapeKind = -1;
		shapeBoxX = cx * grid.tileWidth;
		shapeBoxY = cy * grid.tileHeight;
		shapeBoxW = grid.tileWidth;
		shapeBoxH = grid.tileHeight;
		if (!inside(cx, cy))
			return null;
		final i = cy * width + cx;
		var shape:Null<TileCollide> = null;
		final t = terrainIndex[i];
		if (t >= 0)
			shape = terrainShape(t, cx, cy);
		final bits = overlayBits[i];
		if (bits != 0)
			for (k in 0...overlayBitOf.length)
				if ((overlayBitOf[k] & bits) != 0) {
					final s = terrainShape(k, cx, cy);
					if (s != null)
						shape = s;
				}
		if (anyRiseCollide) {
			resolveCellsChunk(cx, cy);
			if (cut == CUT_WALL) {
				final s = riseShapeAt(slantFace);
				if (s != null && !s.match(CollideNone)) {
					shape = CollideFull;
					shapeKind = 5;
					shapeSource = slantCut;
				}
			} else if (cut != CUT_OPEN) {
				final r = sideRises[i];
				if (r >= 0) {
					final s = riseShapeAt(i);
					final rises = tileset.rises.length;
					// a bridge's deck is for what is on it; what is under it takes the ground's
					final under = r >= rises + rampDefs.length && level != null && level < bridgeDeck[i];
					// a lifted map's raised cell has its side on itself: it is in the way of what is below it
					final onTop = r < rises && lift > 0 && (level == null || level >= levelIndex[i]);
					if (s != null && !under && !onTop) {
						shape = s;
						shapeKind = 2;
						shapeSource = r;
					}
				}
			}
		}
		final tw = grid.tileWidth;
		final th = grid.tileHeight;
		for (li in 0...def.layers.length) {
			final anchor = covers[li][i];
			if (anchor < 0)
				continue;
			final e = entryAt(li, anchor);
			var s = e.collide;
			var kind = 3;
			var index = -1;
			final ax = anchor % width;
			final ay = Std.int(anchor / width);
			final pieces = e.pieces;
			if (pieces != null) {
				index = layerPieceIndex(layerCell[li], layerEntries[li], e.name, ax, ay);
				final p = pieces.get(index);
				if (p != null) {
					s = p;
					kind = 4;
				}
			}
			if (s != null) {
				shape = s;
				shapeKind = kind;
				shapeSource = li;
				shapePiece = anchor;
				shapeAux = index;
				final cell = e.cell;
				final w = cell != null && cell.width != null ? cell.width : 1;
				final h = cell != null && cell.height != null ? cell.height : 1;
				shapeBoxX = (ax - e.anchorX) * tw;
				shapeBoxY = (ay - e.anchorY) * th;
				shapeBoxW = w * tw;
				shapeBoxH = h * th;
			}
		}
		return shape;
	}

	/** The shape of the side a cell has (`sideRises`): its rise's piece's there (`collide { left: … }`), else its rise's, ramp's or bridge's; null for none. **/
	function riseShapeAt(i:Int):Null<TileCollide> {
		if (i < 0)
			return null;
		final r = sideRises[i];
		if (r < 0)
			return null;
		final role = sideRole[i];
		if (role >= 0 && r < risePieceCollide.length) {
			final pieces = risePieceCollide[r];
			if (pieces != null) {
				final p = pieces.get(RISE_PIECES[role]);
				if (p != null)
					return p;
			}
		}
		return riseCollide[r];
	}

	/** The connect16 index a layer cell drawn by an autotile draws at (cx, cy), as `autotileCellPiece` picks it. **/
	function layerPieceIndex(at:Array<Int>, entries:Array<LayerEntry>, name:String, cx:Int, cy:Int):Int {
		inline function same(x:Int, y:Int):Bool {
			final e = x < 0 || y < 0 || x >= width || y >= height ? -1 : at[y * width + x];
			return e >= 0 && entries[e].name == name;
		}
		return (same(cx, cy - 1) ? 1 : 0) | (same(cx + 1, cy) ? 2 : 0) | (same(cx, cy + 1) ? 4 : 0) | (same(cx - 1, cy) ? 8 : 0);
	}

	/** The connect16 index a layer on corners draws at corner (x, y), as `drawCorners` picks it. **/
	function cornerPieceIndex(corners:Array<Int>, entries:Array<LayerEntry>, name:String, x:Int, y:Int):Int {
		final stride = width + 1;
		inline function same(nx:Int, ny:Int):Bool {
			final n = nx < 0 || ny < 0 || nx > width || ny > height ? -1 : corners[ny * stride + nx];
			return n >= 0 && entries[n].name == name;
		}
		return (same(x, y - 1) ? 1 : 0) | (same(x + 1, y) ? 2 : 0) | (same(x, y + 1) ? 4 : 0) | (same(x - 1, y) ? 8 : 0);
	}

	/** The shape a corner of a layer on corners takes (`collisionAtCorner`), its box the cell-sized square centred on it; null for none. **/
	function cornerShapeAt(x:Int, y:Int):Null<TileCollide> {
		shapeKind = -1;
		final square = grid.kind == Orthogonal;
		shapeBoxX = square ? (x - 0.5) * grid.tileWidth : grid.cornerX(x, y);
		shapeBoxY = square ? (y - 0.5) * grid.tileHeight : grid.cornerY(x, y);
		shapeBoxW = grid.tileWidth;
		shapeBoxH = grid.tileHeight;
		if (x < 0 || y < 0 || x > width || y > height)
			return null;
		final at = y * (width + 1) + x;
		var shape:Null<TileCollide> = null;
		for (li in 0...cornerCell.length) {
			final corners = cornerCell[li];
			if (corners == null)
				continue;
			final e = corners[at];
			if (e < 0)
				continue;
			final entries = layerEntries[li];
			final entry = entries[e];
			var s = entry.collide;
			var kind = 7;
			var index = -1;
			final pieces = entry.pieces;
			if (pieces != null) {
				index = cornerPieceIndex(corners, entries, entry.name, x, y);
				final p = pieces.get(index);
				if (p != null) {
					s = p;
					kind = 6;
				}
			}
			if (s != null) {
				shape = s;
				shapeKind = kind;
				shapeSource = li;
				shapePiece = at;
				shapeAux = index;
			}
		}
		return shape;
	}

	/** A terrain's shape on a cell: its autotile piece's there when the autotile gives one, else its own. **/
	function terrainShape(t:Int, cx:Int, cy:Int):Null<TileCollide> {
		final pieces = pieceCollide[t];
		if (pieces != null) {
			final index = pieceIndexAt(t, cx, cy);
			final s = pieces.get(index);
			if (s != null) {
				shapeKind = 1;
				shapeSource = t;
				shapePiece = index;
				return s;
			}
		}
		final s = terrainCollide[t];
		if (s != null) {
			shapeKind = 0;
			shapeSource = t;
		}
		return s;
	}

	/**
		The index of the piece terrain `t`'s autotile draws on a cell, worked out from the cells around
		it as the drawing does (`autotileMask`): a ground's mask is its cells and every terrain's above
		it, a line's or an overlay's its own and those it joins.
	**/
	function pieceIndexAt(t:Int, cx:Int, cy:Int):Int {
		return pieceIndexOf(t, cast pieceFormat[t], cx, cy);
	}

	/** Whether a cell (by its index) is in terrain `t`'s autotile mask, as `pieceIndexAt` reads it for an autotile of `format`. **/
	inline function inPieceMask(t:Int, format:AutotileFormat, n:Int):Bool {
		final joins = joinBitsOf[t];
		return format != Connect16 && joins == 0 ? countedAs(n) >= t : joins != 0 ? (overlayBits[n] & joins) != 0 : terrainIndex[n] == t
			|| joinedIndex[n] == t;
	}

	/** `pieceIndexAt` for an autotile of `format` (a terrain's autotiles share one); -1 for the corner format, whose pieces are on corners. **/
	function pieceIndexOf(t:Int, format:AutotileFormat, cx:Int, cy:Int):Int {
		for (dy in 0...3) {
			final row = pieceMask[dy];
			for (dx in 0...3) {
				final x = cx + dx - 1;
				final y = cy + dy - 1;
				row[dx] = inside(x, y) && inPieceMask(t, format, y * width + x) ? 1 : 0;
			}
		}
		return indexOverPieceMask(format, cx, cy);
	}

	/** The index of an autotile of `format` for the cell at the middle of `pieceMask`, the map's cell (cx, cy); -1 for the corner format. **/
	function indexOverPieceMask(format:AutotileFormat, cx:Int, cy:Int):Int {
		return switch format {
			case Cross: Autotile.getCrossIndex(Autotile.getNeighborMask8(pieceMask, 1, 1));
			case Blob47: Autotile.getBlob47Index(Autotile.getNeighborMask8(pieceMask, 1, 1));
			case Hex64: Autotile.getHexIndex(pieceMask, 1, 1, grid, cx - 1, cy - 1);
			case Connect16: Autotile.getConnect16Index(pieceMask, 1, 1);
			case Corner: -1;
		};
	}

	/** What gave the shape `shapeAt` last found, as `TilemapCollision.from` says it: one string for each, kept (`fromCache`). **/
	function shapeFrom():String {
		final kind = shapeKind;
		if (kind < 0 || kind >= fromCache.length)
			return '';
		final key = shapeFromKey();
		if (key < 0)
			return makeShapeFrom();
		var cache = fromCache[kind];
		if (cache == null) {
			cache = new haxe.ds.IntMap();
			fromCache[kind] = cache;
		}
		var from = cache.get(key);
		if (from == null) {
			from = makeShapeFrom();
			cache.set(key, from);
		}
		return from;
	}

	/** A number for what gave the shape `shapeAt` last found, its own among those of its `shapeKind`; -1 for one too large to keep by. **/
	function shapeFromKey():Int {
		return switch shapeKind {
			case 0 | 2 | 5: shapeSource;
			case 1: shapePiece >= 0 && shapePiece < 256 ? shapeSource * 256 + shapePiece : -1;
			case 3 | 4: entryFromKey(layerCell[shapeSource][shapePiece], shapeKind == 4);
			default: entryFromKey(cornerCell[shapeSource][shapePiece], shapeKind == 6);
		};
	}

	/** `shapeFromKey` for entry `e` of layer `shapeSource`, with its autotile piece's index (`shapeAux`) for a `piece`. **/
	function entryFromKey(e:Int, piece:Bool):Int {
		if (shapeSource < 0 || shapeSource > 0x7FF || e < 0 || e > 0xFFFF)
			return -1;
		final entry = (shapeSource << 16) | e;
		if (!piece)
			return entry;
		return shapeAux >= 0 && shapeAux < 16 ? (entry << 4) | shapeAux : -1;
	}

	function makeShapeFrom():String {
		#if MULTIANIM_ALLOC_TRACK
		fromStrings++;
		#end
		return switch shapeKind {
			case 0: 'terrain ' + tileset.terrains[shapeSource].name;
			case 1: 'autotile ' + tileset.terrains[shapeSource].autotiles[0] + ' ' + shapePiece;
			case 2:
				final rises = tileset.rises.length;
				if (shapeSource < rises) {
					final r = tileset.rises[shapeSource];
					'rise ' + (r.rise == 0 ? "any" : Std.string(r.rise)) + (r.terrain != null ? ' ' + r.terrain : '');
				} else if (shapeSource < rises + rampDefs.length)
					'ramp ' + rampDefs[shapeSource - rises].name;
				else
					'bridge ' + bridgeDefs[shapeSource - rises - rampDefs.length].name;
			case 3: 'cell ' + entryAt(shapeSource, shapePiece).name;
			case 4: 'autotile ' + entryAt(shapeSource, shapePiece).autotile + ' ' + shapeAux;
			case 5: 'cut ' + cutDefs[shapeSource].name;
			case 6: 'autotile ' + layerEntries[shapeSource][cornerCell[shapeSource][shapePiece]].autotile + ' ' + shapeAux;
			case 7: 'cell ' + layerEntries[shapeSource][cornerCell[shapeSource][shapePiece]].name;
			default: '';
		};
	}

	public function mark(name:String):Null<TilemapMarkDef> {
		for (m in def.marks)
			if (m.name == name) return m;
		return null;
	}

	/** Changes a cell's terrain to the one `char` stands for in the legend; the map is drawn again there (see `redraw`). **/
	public function setTerrain(cx:Int, cy:Int, char:String):Void {
		checkInside(cx, cy);
		if (!def.legend.exists(char))
			throw BuilderError.of('tilemap $mapName: "$char" is not in the legend', "tilemap_legend");
		def.terrain[cy] = replaceAt(def.terrain[cy], cx, char);
		final i = cy * width + cx;
		writtenGround[i] = groundOfChar(char);
		terrainIndex[i] = groundDrawnAt(cx, cy);
		overlayCombo[i] = overlaysOfChar(char);
		overlayBits[i] = overlayComboBits[overlayCombo[i]];
		// a rise may be the terrain's own, so a terrain change reaches as far as a level's
		if (def.levels.length > 0)
			touchRises(cx, cy);
		else
			touch(cx, cy, 1);
		refreshRules(cx, cy);
	}

	/**
		Changes a cell's level: the ground raised to `level` (a digit, or a character of the map's
		levels legend that is not a platform's); the map is drawn again there (see `redraw`). With the
		tileset's `levelBlock: w, h` the whole block the cell is in changes (`levelBlockOf`), cut short
		at the map's sides. A ramp, cut or bridge on a cell changed is taken off it.
	**/
	public function setLevel(cx:Int, cy:Int, level:Int):Void {
		checkInside(cx, cy);
		final c = levelChar(level);
		if (levelBlockW == 1 && levelBlockH == 1) {
			setLevelCell(cx, cy, level, c);
			return;
		}
		final x0 = cx - cx % levelBlockW;
		final y0 = cy - cy % levelBlockH;
		for (y in y0...(y0 + levelBlockH < height ? y0 + levelBlockH : height))
			for (x in x0...(x0 + levelBlockW < width ? x0 + levelBlockW : width))
				setLevelCell(x, y, level, c);
	}

	/**
		With `levelBlock: w, h`, every block of the written levels is whole: its cells of the ground
		(a ramp's, a cut's and a bridge's cells aside, which mark the cells they are on) at one level and
		of one platform. `BuilderError` `tilemap_level_block` for the first block that is not.
	**/
	function checkLevelBlocks():Void {
		if ((levelBlockW == 1 && levelBlockH == 1) || def.levels.length == 0)
			return;
		var by = 0;
		while (by < height) {
			var bx = 0;
			while (bx < width) {
				var first = -1;
				for (y in by...(by + levelBlockH < height ? by + levelBlockH : height))
					for (x in bx...(bx + levelBlockW < width ? bx + levelBlockW : width)) {
						final i = y * width + x;
						if ((rampIndex.length > 0 && rampIndex[i] >= 0) || (cutIndex.length > 0 && cutIndex[i] >= 0)
							|| (bridgeIndex.length > 0 && bridgeIndex[i] >= 0))
							continue;
						if (first < 0) {
							first = i;
							continue;
						}
						if (levelIndex[i] != levelIndex[first] || platformIndex[i] != platformIndex[first])
							throw BuilderError.of('tilemap $mapName: its tileset ' + tilesetWords() + ' has levelBlock: $levelBlockW, $levelBlockH, and the block of cells '
								+ bx + ', ' + by + ' to ' + (bx + levelBlockW - 1) + ', ' + (by + levelBlockH - 1) + ' is not whole: cell ' + (first % width) + ', '
								+ Std.int(first / width) + ' is ' + levelWords(first) + ' and cell $x, $y ' + levelWords(i)
								+ ' (the levels rows go in whole blocks, on multiples of the block from the top left)', "tilemap_level_block");
					}
				bx += levelBlockW;
			}
			by += levelBlockH;
		}
	}

	function levelWords(i:Int):String {
		final p = platformIndex[i];
		return 'level ' + levelIndex[i] + (p >= 0 ? ' of platform ' + platformNames[p] : '');
	}

	/** The cells `setLevel` changes for a cell: its `levelBlock` (the cell alone without one), cut short at the map's sides; x1 and y1 past the last. **/
	public function levelBlockOf(cx:Int, cy:Int):{x0:Int, y0:Int, x1:Int, y1:Int} {
		final x0 = cx - cx % levelBlockW;
		final y0 = cy - cy % levelBlockH;
		return {x0: x0, y0: y0, x1: x0 + levelBlockW < width ? x0 + levelBlockW : width, y1: y0 + levelBlockH < height ? y0 + levelBlockH : height};
	}

	/** The levels row's character for the ground at `level`; `tilemap_level` when none stands for it. **/
	function levelChar(level:Int):String {
		var c:Null<String> = level >= 0 && level <= 9 ? String.fromCharCode("0".code + level) : null;
		if (c == null)
			for (key => value in def.levelLegend)
				if (value == level && !def.levelPlatforms.exists(key) && (def.levelRamps == null || !def.levelRamps.exists(key))
					&& (def.levelCuts == null || !def.levelCuts.exists(key)) && (def.levelBridges == null || !def.levelBridges.exists(key))) {
					c = key;
					break;
				}
		if (c == null)
			throw BuilderError.of('tilemap $mapName: no character stands for the ground at level $level (a digit, or one of the levels legend that is not a platform)',
				"tilemap_level");
		return c;
	}

	function setLevelCell(cx:Int, cy:Int, level:Int, c:String):Void {
		if (def.levels.length == 0)
			def.levels = [for (_ in 0...height) StringTools.lpad("", "0", width)];
		def.levels[cy] = replaceAt(def.levels[cy], cx, c);
		levelIndex[cy * width + cx] = level;
		platformIndex[cy * width + cx] = -1;
		if (rampIndex.length > 0)
			rampIndex[cy * width + cx] = -1;
		if (cutIndex.length > 0)
			cutIndex[cy * width + cx] = -1;
		if (bridgeIndex.length > 0)
			bridgeIndex[cy * width + cx] = -1;
		// a rim moved: the cells by it may be drawn as their `rim:` terrain now, or no more
		refreshRimGround(cx - 1, cy - 1, cx + 2, cy + 2);
		touchRises(cx, cy);
		refreshBridges();
		refreshRules(cx, cy);
	}

	/**
		Changes a layer's cell (`" "` for none) at the cell the layer's character is at: an object of
		several cells is placed and removed at its anchor; the map is drawn again there (see `redraw`).
		`BuilderError`s: a cell another object covers (`tilemap_object_covered`: change that object at
		its anchor, `objectAt` says where), an object that would reach outside the map
		(`tilemap_object_outside`) or over another cell of the layer (`tilemap_object_overlap`); nothing
		is changed then.
	**/
	public function setCell(layer:String, cx:Int, cy:Int, char:String):Void {
		checkInside(cx, cy);
		final li = layerIndex(layer);
		if (li < 0)
			throw BuilderError.of('tilemap $mapName has no layer $layer', "tilemap_layer");
		final l = def.layers[li];
		if (cornerCell[li] != null)
			throw BuilderError.of('tilemap $mapName: layer $layer is on corners: setCornerCell(layer, x, y, char) changes it', "tilemap_layer");
		final entries = layerEntries[li];
		final newEntry:Int = char == " " ? -1 : (layerEntryOf[li].exists(char) ? layerEntryOf[li].get(char) : -2);
		if (newEntry == -2)
			throw BuilderError.of('tilemap $mapName: "$char" is not in the legend of layer $layer', "tilemap_legend");
		final cover = covers[li];
		final at = layerCell[li];
		final i = cy * width + cx;
		if (cover[i] >= 0 && cover[i] != i) {
			final a = cover[i];
			throw BuilderError.of('tilemap $mapName: layer $layer: column $cx, row $cy is covered by ' + (entries[at[a]].name) + ' at column ' + (a % width) + ', row ' + Std.int(a / width) + ': change it there',
				"tilemap_object_covered");
		}
		// the old object's cells freed; put back if the new one cannot be placed
		var old:Null<CellRect> = null;
		if (cover[i] == i) {
			old = footprintOf(entries[at[i]].cell, cx, cy);
			fillCover(cover, old, -1);
		}
		var placed:Null<CellRect> = null;
		if (newEntry >= 0) {
			final entry = entries[newEntry];
			placed = footprintOf(entry.cell, cx, cy);
			try {
				placeCover(cover, li, entry.name, cx, cy, placed);
			} catch (e:BuilderError) {
				if (old != null)
					fillCover(cover, old, i);
				throw e;
			}
		}
		l.rows[cy] = replaceAt(l.rows[cy], cx, char);
		// set by the game, a space too: no rule places a cell there again
		final own = layerOwn.length > li ? layerOwn[li] : null;
		if (own != null)
			own[i] = true;
		// a cell drawn by an autotile changes the pieces of the same cell beside it
		final autotiled = (at[i] >= 0 && entries[at[i]].autotile != null) || (newEntry >= 0 && entries[newEntry].autotile != null);
		at[i] = newEntry;
		// a cell that joins a terrain changes the autotiles of the cells around it too
		final joining = anyJoins && ((old != null && joinsAny(old)) || (newEntry >= 0 && entries[newEntry].countsAs >= 0));
		if (anyJoins) {
			if (old != null)
				readJoins(old);
			if (placed != null)
				readJoins(placed);
		}
		final reach = joining || autotiled ? 1 : 0;
		// drawn again where the old and the new one are: their metadata is on every cell they cover
		if (old != null)
			touchRect(old, reach);
		if (placed != null)
			touchRect(placed, reach);
		if (old == null && placed == null)
			touch(cx, cy, reach);
	}

	/**
		The terrain each cell of a rectangle joins, worked out again from every layer: the highest that
		a layer cell covering it says (`countsAs:`), -1 where none does.
	**/
	function readJoins(r:CellRect):Void {
		for (y in r.y0...r.y1)
			for (x in r.x0...r.x1) {
				final index = y * width + x;
				var joined = -1;
				for (li in 0...covers.length) {
					final anchor = covers[li][index];
					if (anchor < 0)
						continue;
					final j = entryAt(li, anchor).countsAs;
					if (j > joined) joined = j;
				}
				joinedIndex[index] = joined;
			}
	}

	/** Whether a cell of a rectangle joins a terrain, as `readJoins` last worked it out. **/
	function joinsAny(r:CellRect):Bool {
		for (y in r.y0...r.y1)
			for (x in r.x0...r.x1)
				if (joinedIndex[y * width + x] >= 0) return true;
		return false;
	}

	/** The terrain a cell counts as for the autotiles: its own, or one a layer cell over it joins, the higher. **/
	inline function countedAs(index:Int):Int {
		final own = terrainIndex[index];
		final joined = joinedIndex[index];
		return joined > own ? joined : own;
	}

	/** Whether terrain `i` is not drawn at a cell: a layer cell over it joins `i` or a terrain above it, and the cell's own is below `i`. **/
	inline function joinedOver(index:Int, i:Int):Bool {
		return joinedIndex[index] >= i && terrainIndex[index] < i;
	}

	/**
		Positions terrain `i`'s autotile draws at (`drawnPositions`) with those taken out where a
		layer cell joins it in place of a cell of its own (`countsAs:`): a cell there, or for the corner
		format a corner whose every cell of the terrain about it is such a cell. The same rows, changed.
	**/
	function withoutJoined(where:Null<Array<Array<Int>>>, i:Int, format:AutotileFormat, r:CellRect):Null<Array<Array<Int>>> {
		if (where == null || !anyJoins)
			return where;
		final ox = passRect.x0;
		final oy = passRect.y0;
		var any = false;
		for (cy in r.y0...r.y1) {
			final row = where[cy - oy];
			for (cx in r.x0...r.x1) {
				if (row[cx - ox] == 0)
					continue;
				var hidden:Bool;
				if (format == Corner) {
					// the four cells about corner (cx, cy): from (cx - 1, cy - 1) to (cx, cy)
					hidden = true;
					for (dy in -1...1)
						for (dx in -1...1) {
							final x = cx + dx;
							final y = cy + dy;
							if (!inside(x, y))
								continue;
							final index = y * width + x;
							if (terrainIndex[index] >= i) hidden = false;
						}
				} else
					hidden = joinedOver(cy * width + cx, i);
				if (hidden)
					row[cx - ox] = 0;
				else
					any = true;
			}
		}
		return any ? where : null;
	}

	function checkInside(cx:Int, cy:Int):Void {
		if (!inside(cx, cy))
			throw BuilderError.of('tilemap $mapName: column $cx, row $cy is outside the map (' + width + 'x$height)', "tilemap_outside");
	}

	function layerIndex(name:String):Int {
		for (i in 0...def.layers.length)
			if (def.layers[i].name == name) return i;
		return -1;
	}

	/** The legend entry of a layer at a cell index, which has a character there. **/
	inline function entryAt(li:Int, index:Int):LayerEntry {
		return layerEntries[li][layerCell[li][index]];
	}

	/** The cells a cell placed at (cx, cy) covers: its own, or for an object of several its `size` about its anchor. **/
	function footprintOf(cell:Null<TilesetCellDef>, cx:Int, cy:Int):CellRect {
		final w = cell != null && cell.width != null ? cell.width : 1;
		final h = cell != null && cell.height != null ? cell.height : 1;
		final ax = cell != null && cell.anchorX != null ? cell.anchorX : 0;
		final ay = cell != null && cell.anchorY != null ? cell.anchorY : 0;
		return {x0: cx - ax, y0: cy - ay, x1: cx - ax + w, y1: cy - ay + h};
	}

	/** A layer's rows read: per cell the entry whose character is there, and every cell's anchor (its cover); the errors `setSource` says. **/
	function readLayer(li:Int):Void {
		final l = def.layers[li];
		final entries = layerEntries[li];
		final of = layerEntryOf[li];
		final cells = width * height;
		final at = [for (_ in 0...cells) -1];
		final cover = [for (_ in 0...cells) -1];
		layerCell.push(at);
		covers.push(cover);
		if (l.on == "corners") {
			// a character a corner, one more each way than the cells; no cell is covered
			final stride = width + 1;
			final corners = [for (_ in 0...stride * (height + 1)) -1];
			for (y in 0...height + 1) {
				final row = l.rows[y];
				for (x in 0...stride) {
					final ch = row.charAt(x);
					if (ch == " ")
						continue;
					final e = of.get(ch);
					if (e != null)
						corners[y * stride + x] = e;
				}
			}
			cornerCell.push(corners);
			return;
		}
		cornerCell.push(null);
		for (cy in 0...height) {
			final row = l.rows[cy];
			for (cx in 0...width) {
				final ch = row.charAt(cx);
				if (ch == " ")
					continue;
				final e = of.get(ch);
				if (e == null)
					continue; // the builder has checked the legend
				at[cy * width + cx] = e;
				placeCover(cover, li, entries[e].name, cx, cy, footprintOf(entries[e].cell, cx, cy));
			}
		}
	}

	/** Marks the cells a cell at (cx, cy) covers as its, once they are inside the map and free. **/
	function placeCover(cover:Array<Int>, li:Int, name:String, cx:Int, cy:Int, r:CellRect):Void {
		final layer = def.layers[li].name;
		if (r.x0 < 0 || r.y0 < 0 || r.x1 > width || r.y1 > height)
			throw BuilderError.of('tilemap $mapName: layer $layer: $name at column $cx, row $cy covers columns ' + r.x0 + ' to ' + (r.x1 - 1) + ', rows ' + r.y0 + ' to ' + (r.y1 - 1) + ', outside the map (' + width + 'x$height)',
				"tilemap_object_outside");
		for (y in r.y0...r.y1)
			for (x in r.x0...r.x1) {
				final other = cover[y * width + x];
				if (other >= 0)
					throw BuilderError.of('tilemap $mapName: layer $layer: $name at column $cx, row $cy covers column $x, row $y, where ' + entryAt(li, other).name + ' at column ' + (other % width) + ', row ' + Std.int(other / width) + ' is already',
						"tilemap_object_overlap");
			}
		fillCover(cover, r, cy * width + cx);
	}

	function fillCover(cover:Array<Int>, r:CellRect, value:Int):Void {
		for (y in r.y0...r.y1)
			for (x in r.x0...r.x1)
				cover[y * width + x] = value;
	}

	/** A cell changed: the chunks within `reach` cells of it are drawn again, next time. **/
	function touch(cx:Int, cy:Int, reach:Int):Void {
		touchChunks(chunkOf(cx - reach), chunkOf(cx + reach), chunkOf(cy - reach), chunkOf(cy + reach));
	}

	/** Cells changed: the chunks within `reach` cells of the rectangle are drawn again, next time. **/
	function touchRect(r:CellRect, reach:Int):Void {
		touchChunks(chunkOf(r.x0 - reach), chunkOf(r.x1 - 1 + reach), chunkOf(r.y0 - reach), chunkOf(r.y1 - 1 + reach));
	}

	/** The column (or row) of chunks a cell's column (or row) is in, however far outside the map. **/
	inline function chunkOf(cell:Int):Int {
		return Math.floor(cell / chunkSize);
	}

	/** The chunks of some columns and rows (both ends included, those outside the map left out) are drawn again, their cells worked out again, next time. **/
	function touchChunks(col0:Int, col1:Int, row0:Int, row1:Int):Void {
		if (col0 < 0) col0 = 0;
		if (row0 < 0) row0 = 0;
		if (col1 >= chunkCols) col1 = chunkCols - 1;
		if (row1 >= chunkRows) row1 = chunkRows - 1;
		for (row in row0...row1 + 1)
			for (col in col0...col1 + 1) {
				final c = chunks[row * chunkCols + col];
				c.dirty = true;
				c.resolved = false;
			}
		changed = true;
		// the rows changed: where a side's run starts may have too
		rowsVersion++;
	}

	/**
		A cell's level or terrain changed, which may change what rise a cell near it has: the sides
		drawn from there reach `span` cells, and a side of several pieces taken in turn is numbered
		from its run's start, so every chunk along the run the cell may be in is drawn again too.
	**/
	function touchRises(cx:Int, cy:Int):Void {
		// a cut reads the cells round its corner, a 2:1 one the cell beside it, and the inner corners
		// between cuts are drawn as the middle
		// an end or a wedge of several pieces reaches as many cells along its run
		final span = maxSpan() > riseEnds ? maxSpan() : riseEnds;
		final reach = (bridgeSpan > span ? bridgeSpan : span) + (cutDefs.length > 0 ? 3 : 1);
		touch(cx, cy, reach);
		for (rise in tileset.rises) {
			if (rise.sides.length < 2)
				continue;
			final step = towardStep(rise.toward);
			if (step.dy != 0)
				touchChunks(0, chunkCols - 1, chunkOf(cy - reach), chunkOf(cy + reach));
			else
				touchChunks(chunkOf(cx - reach), chunkOf(cx + reach), 0, chunkRows - 1);
		}
	}

	/** How far a side reaches from the cell above it: the longest `span` of the tileset's rises. **/
	inline function maxSpan():Int {
		return riseSpan;
	}

	/** The map's tileset as a message names it: `plains + swamp` for a map of several. **/
	function tilesetWords():String {
		final more = def.moreTilesets;
		return more != null && more.length > 0 ? def.tileset + ' + ' + [for (m in more) m.tileset].join(' + ') : def.tileset;
	}

	/** The map as the DevBridge's `map_get` says it: the rows as written, and where it is. **/
	public function describe():Dynamic {
		return {
			name: mapName,
			source: sourceName,
			line: def.line,
			width: width,
			height: height,
			tileSize: tileSize,
			grid: grid.describe(),
			tileset: def.tileset,
			tilesets: [def.tileset].concat([for (m in def.moreTilesets ?? []) m.tileset]),
			legend: mapToObject(def.legend),
			terrain: def.terrain.copy(),
			levels: def.levels.copy(),
			levelLegend: mapToObject(def.levelLegend),
			levelPlatforms: mapToObject(def.levelPlatforms),
			levelRamps: def.levelRamps != null ? mapToObject(def.levelRamps) : {},
			levelCuts: def.levelCuts != null ? mapToObject(def.levelCuts) : {},
			levelBridges: def.levelBridges != null ? mapToObject(def.levelBridges) : {},
			layers: [for (l in def.layers) {name: l.name, sheet: l.sheet, draw: l.draw, on: l.on ?? "cells", legend: mapToObject(l.legend), rows: l.rows.copy()}],
			marks: [for (m in def.marks) m.w != null ? {name: m.name, x: m.x, y: m.y, w: m.w, h: m.h} : {name: m.name, x: m.x, y: m.y}],
			levelBlock: {w: levelBlockW, h: levelBlockH},
			artGaps: artGaps(),
		};
	}

	/**
		Where the tileset has no art for what the map asks (`TilemapArtGap`: a rim with no edge, a drop
		with no side, an autotile piece missing), cell by cell over x0..x1, y0..y1 (x1, y1 past the
		last; the whole map when left out), row by row. Worked out from the rows, nothing drawn: for an
		editor to mark (`showArtGaps`), a game to refuse a change (`gapsIfLevel`, `gapsIfTerrain`), a
		test to hold a map to its art. Sides on the square grid only; a level's edge beside a cut or
		under a ramp's top step (drawn with their own pieces) is not read.
	**/
	public function artGaps(x0 = 0, y0 = 0, ?x1:Int, ?y1:Int):Array<TilemapArtGap> {
		final out:Array<TilemapArtGap> = [];
		final xs = x0 > 0 ? x0 : 0;
		final ys = y0 > 0 ? y0 : 0;
		final xe:Int = x1 == null || x1 > width ? width : x1;
		final ye:Int = y1 == null || y1 > height ? height : y1;
		for (cy in ys...ye)
			for (cx in xs...xe)
				gapsOfCell(cx, cy, out);
		return out;
	}

	/**
		The art gaps `setLevel(cx, cy, level)` would make (its whole `levelBlock`), none of those there
		now: empty when the tileset draws the change whole. Nothing is changed. `tilemap_level` as
		`setLevel` throws it.
	**/
	public function gapsIfLevel(cx:Int, cy:Int, level:Int):Array<TilemapArtGap> {
		checkInside(cx, cy);
		levelChar(level);
		final b = levelBlockOf(cx, cy);
		final rx0 = b.x0 - 2;
		final ry0 = b.y0 - 2;
		final rx1 = b.x1 + 2;
		final ry1 = b.y1 + 2;
		final before = artGaps(rx0, ry0, rx1, ry1);
		final saved:Array<Int> = [];
		for (y in b.y0...b.y1)
			for (x in b.x0...b.x1) {
				final i = y * width + x;
				saved.push(levelIndex[i]);
				saved.push(platformIndex[i]);
				saved.push(rampIndex.length > 0 ? rampIndex[i] : -1);
				saved.push(cutIndex.length > 0 ? cutIndex[i] : -1);
				saved.push(bridgeIndex.length > 0 ? bridgeIndex[i] : -1);
				levelIndex[i] = level;
				platformIndex[i] = -1;
				if (rampIndex.length > 0) rampIndex[i] = -1;
				if (cutIndex.length > 0) cutIndex[i] = -1;
				if (bridgeIndex.length > 0) bridgeIndex[i] = -1;
			}
		final grounds = savedGrounds(b.x0 - 1, b.y0 - 1, b.x1 + 1, b.y1 + 1);
		refreshRimGround(b.x0 - 1, b.y0 - 1, b.x1 + 1, b.y1 + 1);
		final after = artGaps(rx0, ry0, rx1, ry1);
		var k = 0;
		for (y in b.y0...b.y1)
			for (x in b.x0...b.x1) {
				final i = y * width + x;
				levelIndex[i] = saved[k++];
				platformIndex[i] = saved[k++];
				final ramp = saved[k++];
				final cut = saved[k++];
				final bridge = saved[k++];
				if (rampIndex.length > 0) rampIndex[i] = ramp;
				if (cutIndex.length > 0) cutIndex[i] = cut;
				if (bridgeIndex.length > 0) bridgeIndex[i] = bridge;
			}
		restoreGrounds(b.x0 - 1, b.y0 - 1, b.x1 + 1, b.y1 + 1, grounds);
		return newGaps(before, after);
	}

	/**
		The art gaps `setTerrain(cx, cy, char)` would make, none of those there now: empty when the
		tileset draws the change whole (dirt on a plateau's rim, where only grass has an edge, is not).
		Nothing is changed. `tilemap_legend` as `setTerrain` throws it.
	**/
	public function gapsIfTerrain(cx:Int, cy:Int, char:String):Array<TilemapArtGap> {
		checkInside(cx, cy);
		if (!def.legend.exists(char))
			throw BuilderError.of('tilemap $mapName: "$char" is not in the legend', "tilemap_legend");
		final rx0 = cx - 2;
		final ry0 = cy - 2;
		final rx1 = cx + 3;
		final ry1 = cy + 3;
		final before = artGaps(rx0, ry0, rx1, ry1);
		final i = cy * width + cx;
		final written = writtenGround[i];
		final drawn = terrainIndex[i];
		final bits = overlayBits[i];
		writtenGround[i] = groundOfChar(char);
		terrainIndex[i] = groundDrawnAt(cx, cy);
		overlayBits[i] = overlayComboBits[overlaysOfChar(char)];
		final after = artGaps(rx0, ry0, rx1, ry1);
		writtenGround[i] = written;
		terrainIndex[i] = drawn;
		overlayBits[i] = bits;
		return newGaps(before, after);
	}

	function savedGrounds(x0:Int, y0:Int, x1:Int, y1:Int):Array<Int> {
		return [
			for (y in (y0 > 0 ? y0 : 0)...(y1 < height ? y1 : height))
				for (x in (x0 > 0 ? x0 : 0)...(x1 < width ? x1 : width))
					terrainIndex[y * width + x]
		];
	}

	function restoreGrounds(x0:Int, y0:Int, x1:Int, y1:Int, grounds:Array<Int>):Void {
		var k = 0;
		for (y in (y0 > 0 ? y0 : 0)...(y1 < height ? y1 : height))
			for (x in (x0 > 0 ? x0 : 0)...(x1 < width ? x1 : width))
				terrainIndex[y * width + x] = grounds[k++];
	}

	/** The gaps of `after` that `before` has not (by cell, kind and side). **/
	static function newGaps(before:Array<TilemapArtGap>, after:Array<TilemapArtGap>):Array<TilemapArtGap> {
		final known:Map<String, Bool> = [for (g in before) gapKey(g) => true];
		return [for (g in after) if (!known.exists(gapKey(g))) g];
	}

	static function gapKey(g:TilemapArtGap):String {
		return g.x + ',' + g.y + ',' + g.kind + ',' + (g.toward ?? '');
	}

	/** A cell's gaps, at most one of each kind (a side's one a direction), into `out`. **/
	function gapsOfCell(cx:Int, cy:Int, out:Array<TilemapArtGap>):Void {
		final i = cy * width + cx;
		final t = terrainIndex[i];
		final terrain:Null<String> = t >= 0 ? tileset.terrains[t].name : null;
		final level = levelIndex[i];
		// its level's edge
		if (edgeNames.length > 0 && onLevelRim(cx, cy) && !nearCut(cx, cy) && !(rampTops && rampTopPiece(cx, cy) != null)) {
			final edge = edgeOfCell(cx, cy);
			if (edge == null)
				out.push({x: cx, y: cy, kind: "edge", terrain: terrain, level: level, toward: null, autotile: null, index: -1,
					message: 'cell $cx, $cy is on the rim of level $level, ' + (terrain ?? 'no terrain') + ', and tileset ' + tilesetWords()
					+ ' has no edge for it (edge: for every terrain, or edge ' + (terrain ?? '<terrain>') + ':): its outline is not drawn'});
			else
				levelPieceGap(edge, cx, cy, level, terrain, out);
		}
		// its sides
		if (grid.kind == Orthogonal && towardNames.length > 0 && level > 0 && platformIndex[i] < 0 && (cutIndex.length == 0 || cutIndex[i] < 0)
			&& (rampIndex.length == 0 || rampIndex[i] < 0))
			for (k in 0...towardNames.length) {
				final step = towardStep(towardNames[k]);
				final nx = cx + step.dx;
				final ny = cy + step.dy;
				final levels = riseToward(cx, cy, step.dx, step.dy);
				if (levels <= 0 || (rampIndex.length > 0 && rampIndex[ny * width + nx] >= 0))
					continue;
				if (riseOf(i, k, levels) < 0)
					out.push({x: cx, y: cy, kind: "side", terrain: terrain, level: level, toward: towardNames[k], autotile: null, index: -1,
						message: 'cell $cx, $cy drops $levels level' + (levels == 1 ? '' : 's') + ' toward ' + towardNames[k] + ' from ' + (terrain ?? 'no terrain')
						+ ', and tileset ' + tilesetWords() + ' has no rise for it (rise $levels, rise any, or one for the terrain): no side is drawn'});
			}
		// its terrain's autotile, and its overlays'
		if (t >= 0)
			terrainPieceGap(t, cx, cy, level, terrain, out);
		final bits = overlayBits[i];
		if (bits != 0)
			for (o in 0...tileset.terrains.length)
				if ((overlayBitOf[o] & bits) != 0) terrainPieceGap(o, cx, cy, level, terrain, out);
	}

	/** Whether a cut is on the cell or one beside it (8): its pieces stand in for the edge there. **/
	function nearCut(cx:Int, cy:Int):Bool {
		if (cutIndex.length == 0 || cutDefs.length == 0)
			return false;
		for (dy in -1...2)
			for (dx in -1...2)
				if (inside(cx + dx, cy + dy) && cutIndex[(cy + dy) * width + cx + dx] >= 0) return true;
		return false;
	}

	/** Whether an autotile has its own piece for an index (`TileMapTiles.autotileHasPiece`). **/
	inline function hasPiece(autotile:String, index:Int):Bool {
		final has = tiles.autotileHasPiece;
		return has == null || has(autotile, index);
	}

	/** A missing piece of a level's edge on a rim cell, into `out`. **/
	function levelPieceGap(edge:String, cx:Int, cy:Int, level:Int, terrain:Null<String>, out:Array<TilemapArtGap>):Void {
		final format = tiles.autotileFormat(edge);
		if (format == Corner) {
			for (oy in 0...2)
				for (ox in 0...2) {
					final x = cx + ox;
					final y = cy + oy;
					final index = (filledAt(x - 1, y - 1, level) ? 1 : 0) | (filledAt(x, y - 1, level) ? 2 : 0) | (filledAt(x - 1, y, level) ? 4 : 0)
						| (filledAt(x, y, level) ? 8 : 0);
					if (index != 0 && index != 15 && !hasPiece(edge, index)) {
						out.push(pieceGap(cx, cy, level, terrain, edge, index, false));
						return;
					}
				}
			return;
		}
		for (dy in 0...3) {
			final row = pieceMask[dy];
			for (dx in 0...3)
				row[dx] = filledAt(cx + dx - 1, cy + dy - 1, level) ? 1 : 0;
		}
		final index = indexOverPieceMask(format, cx, cy);
		final pattern = format == Cross && !Autotile.crossHasPiece(Autotile.getNeighborMask8(pieceMask, 1, 1));
		if (pattern || !hasPiece(edge, index))
			out.push(pieceGap(cx, cy, level, terrain, edge, index, pattern));
	}

	/** A missing piece of terrain `t`'s autotiles on a cell of it, into `out`. **/
	function terrainPieceGap(t:Int, cx:Int, cy:Int, level:Int, terrain:Null<String>, out:Array<TilemapArtGap>):Void {
		final autotiles = tileset.terrains[t].autotiles;
		if (autotiles.length == 0)
			return;
		final format = tiles.autotileFormat(autotiles[0]);
		if (format == Corner) {
			for (oy in 0...2)
				for (ox in 0...2) {
					final x = cx + ox;
					final y = cy + oy;
					inline function on(px:Int, py:Int):Bool
						return inside(px, py) && inPieceMask(t, format, py * width + px);
					final index = (on(x - 1, y - 1) ? 1 : 0) | (on(x, y - 1) ? 2 : 0) | (on(x - 1, y) ? 4 : 0) | (on(x, y) ? 8 : 0);
					if (index != 0)
						for (a in autotiles)
							if (!hasPiece(a, index)) {
								out.push(pieceGap(cx, cy, level, terrain, a, index, false));
								return;
							}
				}
			return;
		}
		final index = pieceIndexOf(t, format, cx, cy);
		final pattern = format == Cross && !Autotile.crossHasPiece(Autotile.getNeighborMask8(pieceMask, 1, 1));
		for (a in autotiles)
			if (pattern || !hasPiece(a, index)) {
				out.push(pieceGap(cx, cy, level, terrain, a, index, pattern));
				return;
			}
	}

	function pieceGap(cx:Int, cy:Int, level:Int, terrain:Null<String>, autotile:String, index:Int, pattern:Bool):TilemapArtGap {
		return {
			x: cx,
			y: cy,
			kind: "piece",
			terrain: terrain,
			level: level,
			toward: null,
			autotile: autotile,
			index: index,
			message: pattern ? 'cell $cx, $cy: autotile $autotile (cross) has no piece for the cells around it (of its 13, none is a ledge one cell wide, a step of one cell, a cell alone or two notches): piece $index is drawn in its place' : 'cell $cx, $cy: autotile $autotile has no piece $index of its own (allowPartialMapping draws the closest one in its place)',
		};
	}

	/** `showArtGaps`'s marks drawn again when the rows changed since. **/
	function drawGapOverlay():Void {
		if (gapOverlayVersion == rowsVersion && gapOverlay != null)
			return;
		gapOverlayVersion = rowsVersion;
		var g = gapOverlay;
		if (g == null) {
			g = new h2d.Graphics(this);
			gapOverlay = g;
		} else
			g.clear();
		final w = grid.tileWidth;
		final h = grid.tileHeight;
		var lastX = -1;
		var lastY = -1;
		for (gap in artGaps()) {
			if (gap.x == lastX && gap.y == lastY)
				continue;
			lastX = gap.x;
			lastY = gap.y;
			final c = grid.center(gap.x, gap.y);
			final x = c.x - w / 2;
			final y = c.y - h / 2 - liftAt(gap.x, gap.y);
			g.beginFill(0xFF00FF, 0.3);
			g.lineStyle(1, 0xFF00FF, 1.0);
			g.drawRect(x + 0.5, y + 0.5, w - 1, h - 1);
			g.endFill();
		}
	}

	/**
		The clock a layer entry of `cell` with these frames plays by: the cell's, for its frame count,
		made once a source and shared by every layer that places it; -1 when the cell does not play its
		frames (no `fps:`, or a single frame).
	**/
	function cellClockOf(cell:Null<TilesetCellDef>, frames:Array<MapFrame>, made:Map<String, Int>):Int {
		final fps = cell != null ? cell.fps : null;
		if (cell == null || fps == null || frames.length < 2)
			return -1;
		final key = cell.name + "/" + frames.length;
		final known = made.get(key);
		if (known != null)
			return known;
		animClocks.push({time: 0.0, index: 0, frames: frames.length, seconds: 1 / fps});
		made.set(key, animClocks.length - 1);
		return animClocks.length - 1;
	}

	/**
		Steps the animations (the terrains', the cells' that play their frames) and sorts the actors by
		their feet. Only `sync` calls it, with the frame's time, so a map moves by itself while it is
		drawn and a game has nothing to call.
	**/
	function step(dt:Float):Void {
		for (i in 0...animClocks.length) {
			final clock = animClocks[i];
			final frames = clock.frames;
			if (frames < 2)
				continue;
			final duration = clock.seconds;
			clock.time += dt;
			var index = clock.index;
			if (clock.time >= duration) {
				// every frame passed at once, so a long step (after a pause) costs no more than a short one
				final passed = Math.ffloor(clock.time / duration);
				clock.time -= passed * duration;
				if (clock.time < 0)
					clock.time = 0;
				index = (index + Std.int(passed % frames)) % frames;
			}
			if (index != clock.index) {
				clock.index = index;
				for (c in chunks)
					for (a in c.animated)
						if (a.terrain == i)
							showFrame(a.frames, index);
			}
		}
		if (sortActors) {
			if (actorLevelCount > 0 && bridgeDefs.length > 0)
				sortActorsOverBridges();
			else
				actors.ysort(0);
		}
	}

	/**
		The actors sorted by their feet as `ysort` does, but an actor whose level (`setActorLevel`) is
		as high as the deck of a bridge under its feet sorts just after that bridge, so it is drawn on
		it; what has no level, or a lower one, sorts by its feet and passes under. Stable, as `ysort`.
	**/
	function sortActorsOverBridges():Void {
		final children:Array<h2d.Object> = @:privateAccess actors.children;
		final count:Int = @:privateAccess actors.layerCount > 0 ? @:privateAccess actors.layersIndexes[0] : 0;
		if (count < 2)
			return;
		final keys = sortKeys;
		for (k in 0...count)
			keys[k] = actorSortKey(children[k]);
		var keyMax = keys[0];
		for (pos in 1...count) {
			final c = children[pos];
			final key = keys[pos];
			if (key < keyMax) {
				var p = pos - 1;
				while (p >= 0 && key < keys[p]) {
					children[p + 1] = children[p];
					keys[p + 1] = keys[p];
					p--;
				}
				children[p + 1] = c;
				keys[p + 1] = key;
				if (@:privateAccess c.allocated)
					@:privateAccess c.onHierarchyMoved(false);
			} else
				keyMax = key;
		}
	}

	/** What an actor sorts by: its feet, or just past the bridge it stands on (`sortActorsOverBridges`). **/
	function actorSortKey(o:h2d.Object):Float {
		final level = actorLevels.get(o);
		if (level == null)
			return o.y;
		grid.toCell(o.x, o.y, feetCell);
		if (!inside(feetCell.x, feetCell.y))
			return o.y;
		final i = feetCell.y * width + feetCell.x;
		if (bridgeDir[i] < 0 || bridgeDeck[i] > level)
			return o.y;
		final over = bridgeSortY(i) + 0.25;
		return over > o.y ? over : o.y;
	}

	/** A run of an animated terrain's frames in a chunk (off the square grid, in its place back to front): shown as the terrain's clock says, stepped with the rest. **/
	function animate(c:Chunk, terrain:Int, frames:Array<h2d.Object>):Void {
		showFrame(frames, animClocks[terrain].index);
		c.animated.push({terrain: terrain, frames: frames});
	}

	static function showFrame(frames:Array<h2d.Object>, index:Int):Void {
		for (k in 0...frames.length)
			frames[k].visible = k == index;
	}

	override function sync(ctx:h2d.RenderContext) {
		// what is in view first, so a chunk out of it is not drawn at all
		applyCulling();
		drawDirty(true);
		step(ctx.elapsedTime);
		if (showArtGaps)
			drawGapOverlay();
		super.sync(ctx);
	}

	override function onAdd() {
		super.onAdd();
		if (!showing.contains(this))
			showing.push(this);
	}

	override function onRemove() {
		showing.remove(this);
		super.onRemove();
	}

	/** Hot reload: every map in a scene read from `path` is read again from its new builder. **/
	public static function builderReplaced(path:String, refresh:TileMap->Void):Void {
		for (map in showing.copy())
			if (map.sourceName == path)
				refresh(map);
	}

	// ===================== Culling =====================

	/**
		Shows the chunks the view reaches and hides the rest; every chunk when there is no view.
		Only the chunks the view reached last time and those it reaches now are looked at: the rest
		are hidden already.
	**/
	function applyCulling():Void {
		var view = cullRect;
		if (view == null && cullToScene) {
			final scene = getScene();
			if (scene != null)
				view = localRectOf(scene);
		}
		if (view == null) {
			// no view: the parallax layers drawn as written
			placeParallax(0, 0);
			if (!shownAll)
				for (c in chunks)
					showChunk(c, true);
			shownAll = true;
			return;
		}
		final stamp = ++cullStamp;
		final wanted = nextShown;
		wanted.resize(0);
		markInView(view, stamp, wanted);
		// a parallax layer moved by (1 - parallax) times the view's top-left shows its cells seen
		// through the view moved back as far: the chunks it reaches there are shown too
		placeParallax(view.x, view.y);
		for (li in parallaxLayers) {
			final v = parallaxView;
			v.x = view.x * parallaxX[li];
			v.y = view.y * parallaxY[li];
			v.w = view.w;
			v.h = view.h;
			markInView(v, stamp, wanted);
		}
		if (shownAll) {
			for (c in chunks)
				showChunk(c, c.stamp == stamp);
		} else {
			for (c in shownChunks)
				if (c.stamp != stamp)
					showChunk(c, false);
			for (c in wanted)
				showChunk(c, true);
		}
		nextShown = shownChunks;
		shownChunks = wanted;
		shownAll = false;
	}

	/** The chunks a view reaches, not yet marked by this culling (`stamp`), marked and put in `into`. **/
	function markInView(view:PixelRect, stamp:Int, into:Array<Chunk>):Void {
		// the columns and rows of chunks the view may reach: a corner autotile reaches half a tile
		// past its cells, and an object of several cells as far past its anchor as it covers or
		// its image does, so a chunk within that of the view is shown (`cullMargin`)
		var col0, col1, row0, row1;
		if (grid.kind == Orthogonal) {
			final side = chunkSize * tileSize;
			col0 = Math.floor((view.x - cullMargin) / side);
			col1 = Math.floor((view.x + view.w + cullMargin) / side);
			row0 = Math.floor((view.y - cullMargin) / side);
			row1 = Math.floor((view.y + view.h + cullMargin) / side);
		} else {
			// the cells at the corners of the view and its margin; a diamond or a band of hexes in
			// view lies within the rectangle of cells they span
			var cx0 = 0x7FFFFFFF, cy0 = 0x7FFFFFFF, cx1 = -0x7FFFFFFF, cy1 = -0x7FFFFFFF;
			final p = scratchCell;
			for (corner in 0...4) {
				grid.toCell(corner & 1 == 0 ? view.x - cullMargin : view.x + view.w + cullMargin,
					corner < 2 ? view.y - cullMargin : view.y + view.h + cullMargin, p);
				if (p.x < cx0) cx0 = p.x;
				if (p.x > cx1) cx1 = p.x;
				if (p.y < cy0) cy0 = p.y;
				if (p.y > cy1) cy1 = p.y;
			}
			col0 = chunkOf(cx0 - 1);
			col1 = chunkOf(cx1 + 1);
			row0 = chunkOf(cy0 - 1);
			row1 = chunkOf(cy1 + 1);
		}
		if (col0 < 0) col0 = 0;
		if (row0 < 0) row0 = 0;
		if (col1 >= chunkCols) col1 = chunkCols - 1;
		if (row1 >= chunkRows) row1 = chunkRows - 1;
		for (row in row0...row1 + 1)
			for (col in col0...col1 + 1) {
				final c = chunks[row * chunkCols + col];
				if (c.stamp != stamp && inView(c, view)) {
					c.stamp = stamp;
					into.push(c);
				}
			}
	}

	/** Whether a view reaches a chunk: within `cullMargin` of its cells, as far as what it draws reaches past them. **/
	function inView(c:Chunk, view:PixelRect):Bool {
		if (grid.kind == Orthogonal)
			return c.rect.x1 * tileSize + cullMargin > view.x && c.rect.x0 * tileSize - cullMargin < view.x + view.w
				&& c.rect.y1 * tileSize + cullMargin > view.y && c.rect.y0 * tileSize - cullMargin < view.y + view.h;
		final b = grid.bounds(c.rect.x0, c.rect.y0, c.rect.x1, c.rect.y1, scratchBounds);
		return b.xMax + cullMargin > view.x && b.xMin - cullMargin < view.x + view.w && b.yMax + cullMargin > view.y
			&& b.yMin - cullMargin < view.y + view.h;
	}

	/** Shows or hides a chunk: its parts of the passes and its objects among the actors. **/
	static function showChunk(c:Chunk, visible:Bool):Void {
		if (c.shown == visible)
			return;
		c.shown = visible;
		for (part in c.parts)
			if (part != null) part.visible = visible;
		for (p in c.halfRows)
			p.visible = visible;
		for (o in c.objects)
			o.visible = visible;
	}

	/** The scene's whole view in the map's own coordinates: a box around its four corners, in `sceneRect`. **/
	function localRectOf(scene:h2d.Scene):PixelRect {
		var minX = Math.POSITIVE_INFINITY, minY = Math.POSITIVE_INFINITY;
		var maxX = Math.NEGATIVE_INFINITY, maxY = Math.NEGATIVE_INFINITY;
		final p = scratchPoint;
		for (corner in 0...4) {
			p.set(corner & 1 == 0 ? 0 : scene.width, corner < 2 ? 0 : scene.height);
			globalToLocal(p);
			if (p.x < minX) minX = p.x;
			if (p.x > maxX) maxX = p.x;
			if (p.y < minY) minY = p.y;
			if (p.y > maxY) maxY = p.y;
		}
		final r = sceneRect;
		r.x = minX;
		r.y = minY;
		r.w = maxX - minX;
		r.h = maxY - minY;
		return r;
	}

	// ===================== Drawing =====================

	/**
		Draws everything again from the rows, now: new definitions, or cells changed since. A chunk
		is drawn by itself when it is next in view, so this is for drawing them all sooner, whatever
		the view.
	**/
	public function redraw():Void {
		for (c in chunks)
			c.dirty = true;
		// drawDirty draws nothing while nothing changed: a map drawn whole already is redrawn too
		changed = true;
		drawDirty(false);
	}

	/**
		Draws the dirty chunks, those in view only when `onlyVisible`; nothing when none is. With a
		view, only the chunks culling showed are looked at: a dirty chunk out of view waits for it
		without costing every frame a look at every chunk.
	**/
	function drawDirty(onlyVisible:Bool):Void {
		if (!changed)
			return;
		var todo:Null<Array<Chunk>> = null;
		inline function check(c:Chunk) {
			#if MULTIANIM_ALLOC_TRACK
			chunkChecks++;
			#end
			if (c.dirty && (!onlyVisible || c.shown)) {
				if (todo == null)
					todo = [];
				todo.push(c);
			}
		}
		if (onlyVisible && !shownAll) {
			for (c in shownChunks)
				check(c);
		} else {
			for (c in chunks)
				check(c);
		}
		if (todo != null)
			drawChunks(todo);
	}

	/** Works out the sides and metadata of the chunk a cell is in, if they changed: what `sideAt` and `metadataAt` read, drawing nothing. **/
	function resolveCellsChunk(cx:Int, cy:Int):Void {
		final c = chunks[Std.int(cy / chunkSize) * chunkCols + Std.int(cx / chunkSize)];
		if (!c.resolved)
			resolveChunk(c);
	}

	/** Draws some chunks in one pass, whose masks cover them and a cell around: as far as an autotile's index looks. **/
	function drawChunks(todo:Array<Chunk>):Void {
		var x0 = width, y0 = height, x1 = 0, y1 = 0;
		for (c in todo) {
			if (c.rect.x0 < x0) x0 = c.rect.x0;
			if (c.rect.y0 < y0) y0 = c.rect.y0;
			if (c.rect.x1 > x1) x1 = c.rect.x1;
			if (c.rect.y1 > y1) y1 = c.rect.y1;
		}
		beginPass({
			x0: x0 > 0 ? x0 - 1 : 0,
			y0: y0 > 0 ? y0 - 1 : 0,
			x1: x1 < width ? x1 + 1 : width,
			y1: y1 < height ? y1 + 1 : height,
		});
		for (c in todo)
			drawChunk(c);
		endPass();
		final s = smooth;
		if (s != null)
			for (c in todo)
				smoothChunk(c, s);
		changed = false;
		for (c in chunks)
			if (c.dirty) {
				changed = true;
				break;
			}
	}

	/** The masks a pass needs are made once, over its rectangle, as a chunk first asks for them. **/
	function beginPass(rect:CellRect):Void {
		passRect = rect;
		passTerrainMasks = [for (_ in tileset.terrains) null];
		passOwnTerrainMasks = [for (_ in tileset.terrains) null];
		passOverlayOwnMasks = [for (_ in tileset.terrains) null];
		passTransitionMasks = [for (_ in tileset.transitions) null];
		passLevelMasks = [];
		passPlatformMasks = [];
		passHighest = -1;
	}

	function endPass():Void {
		passTerrainMasks = [];
		passOwnTerrainMasks = [];
		passOverlayOwnMasks = [];
		passTransitionMasks = [];
		passLevelMasks = [];
		passPlatformMasks = [];
	}

	/**
		Rows for a grid over a rectangle of positions, the pass rectangle's corner its `[0][0]`: the
		rows above it empty, each row's positions before it 0 (a cell at most, the margin around a
		chunk), the rest 0 to be set. An autotile walks just the rectangle, and what reads it
		(`Autotile.isFilled`) takes a missing position as 0.
	**/
	function gridOver(r:CellRect):Array<Array<Int>> {
		final rows:Array<Array<Int>> = [for (_ in 0...r.y0 - passRect.y0) EMPTY_ROW];
		final cols = r.x1 - passRect.x0;
		for (_ in r.y0...r.y1)
			rows.push([for (_ in 0...cols) 0]);
		return rows;
	}

	/**
		The mask terrain `i`'s autotile is drawn over: a ground's (blob47, corner, …) is its cells and
		those of every terrain above it, so the terrains above stand on it; a line's (`connect16`, a
		road) is its own cells alone, so it joins only its own and runs under nothing else.
	**/
	function autotileMask(i:Int, format:AutotileFormat):Array<Array<Int>> {
		final joins = joinBitsOf[i];
		if (format != Connect16 && joins == 0)
			return terrainMask(i);
		var mask = passOwnTerrainMasks[i];
		if (mask == null) {
			mask = gridOver(passRect);
			for (cy in passRect.y0...passRect.y1) {
				final row = mask[cy - passRect.y0];
				for (cx in passRect.x0...passRect.x1) {
					final index = cy * width + cx;
					// an overlay: its own cells and those of the overlays it joins; a line: its own cells and
					// those a layer cell joins it on (`countsAs:` on a cell)
					row[cx - passRect.x0] = (joins != 0 ? (overlayBits[index] & joins) != 0 : terrainIndex[index] == i || joinedIndex[index] == i) ? 1 : 0;
				}
			}
			passOwnTerrainMasks[i] = mask;
		}
		return mask;
	}

	/**
		The mask of the positions terrain `i` draws at, given the mask its autotile is indexed over: that
		same mask, but an overlay that joins others draws on its own cells alone (`mask` counts theirs).
	**/
	function drawMask(i:Int, mask:Array<Array<Int>>):Array<Array<Int>> {
		final bit = overlayBitOf[i];
		if (bit == 0 || joinBitsOf[i] == bit)
			return mask;
		var own = passOverlayOwnMasks[i];
		if (own == null) {
			own = gridOver(passRect);
			for (cy in passRect.y0...passRect.y1) {
				final row = own[cy - passRect.y0];
				for (cx in passRect.x0...passRect.x1)
					row[cx - passRect.x0] = (overlayBits[cy * width + cx] & bit) != 0 ? 1 : 0;
			}
			passOverlayOwnMasks[i] = own;
		}
		return own;
	}

	/**
		The mask transition `ti`'s autotile is indexed over: its terrain's own (`own`, `autotileMask`),
		and for a transition with `ignore:` the cells of the terrains it ignores too, so its edge faces
		the terrain it is drawn toward and none of them. Made once a pass, as the terrains' masks are.
		With `ignore: none` its cells of no terrain and the map's edge as well, the mask a position wider
		on every side (`transitionGroup` and `placeAutotileTile` read it so).
	**/
	function transitionMask(ti:Int, own:Array<Array<Int>>):Array<Array<Int>> {
		final ignored = transitionIgnored[ti];
		if (ignored == null)
			return own;
		var mask = passTransitionMasks[ti];
		if (mask == null && ignoresNone(ti)) {
			// `ignore: none`: a position more on every side, its [0][0] up and left of the pass's corner, so
			// the map's edge counts as own too (outside the map, 1; inside it but outside the pass, 0 as
			// in every pass mask)
			mask = [];
			for (cy in passRect.y0 - 1...passRect.y1 + 1) {
				final row:Array<Int> = [];
				for (cx in passRect.x0 - 1...passRect.x1 + 1) {
					final inPass = cx >= passRect.x0 && cx < passRect.x1 && cy >= passRect.y0 && cy < passRect.y1;
					final t = inPass ? terrainIndex[cy * width + cx] : -1;
					row.push(!inside(cx, cy)
						|| (inPass && (Autotile.isFilled(own, cx - passRect.x0, cy - passRect.y0) || t < 0 || ignored[t])) ? 1 : 0);
				}
				mask.push(row);
			}
			passTransitionMasks[ti] = mask;
		}
		if (mask == null) {
			mask = gridOver(passRect);
			for (cy in passRect.y0...passRect.y1) {
				final row = mask[cy - passRect.y0];
				final ownRow = own[cy - passRect.y0];
				for (cx in passRect.x0...passRect.x1) {
					final t = terrainIndex[cy * width + cx];
					row[cx - passRect.x0] = ownRow[cx - passRect.x0] != 0 || (t >= 0 && ignored[t]) ? 1 : 0;
				}
			}
			passTransitionMasks[ti] = mask;
		}
		return mask;
	}

	/** Whether transition `ti` says `ignore: none`: its mask then has a ring outside the pass (`transitionMask`). **/
	inline function ignoresNone(ti:Int):Bool {
		final ignored = transitionIgnored[ti];
		return ignored != null && ignored[ignored.length - 1];
	}

	/**
		Transition `ti`'s autotile over its mask (`transitionMask` of `own`) at the positions `where` (the
		pass's corner its `[0][0]`), drawn for terrain `i`.
	**/
	function transitionGroup(ti:Int, autotile:String, own:Array<Array<Int>>, where:Array<Array<Int>>, i:Int):h2d.TileGroup {
		final mask = transitionMask(ti, own);
		if (!ignoresNone(ti))
			return autotileGroup(autotile, mask, where, passRect.x0, passRect.y0, i);
		// the mask starts a position up and left of the pass: the positions are moved with it
		final ringed:Array<Array<Int>> = [EMPTY_ROW];
		for (row in where)
			ringed.push(row.length == 0 ? EMPTY_ROW : [0].concat(row));
		return autotileGroup(autotile, mask, ringed, passRect.x0 - 1, passRect.y0 - 1, i);
	}

	/** Terrain `i`'s cells and those of every terrain above it, within the pass. **/
	function terrainMask(i:Int):Array<Array<Int>> {
		var mask = passTerrainMasks[i];
		if (mask == null) {
			mask = gridOver(passRect);
			for (cy in passRect.y0...passRect.y1) {
				final row = mask[cy - passRect.y0];
				for (cx in passRect.x0...passRect.x1)
					row[cx - passRect.x0] = countedAs(cy * width + cx) >= i ? 1 : 0;
			}
			passTerrainMasks[i] = mask;
		}
		return mask;
	}

	/** The ground's cells at `level` or above, platforms left out, within the pass. **/
	function levelMask(level:Int):Array<Array<Int>> {
		var mask = passLevelMasks.get(level);
		if (mask == null) {
			mask = gridOver(passRect);
			for (cy in passRect.y0...passRect.y1) {
				final row = mask[cy - passRect.y0];
				for (cx in passRect.x0...passRect.x1) {
					final i = cy * width + cx;
					// a ramp counts as the higher level its side climbs to, so the edge is open toward it; a
					// standing bridge as its deck, flush with the ground at its ends, so the rim is open
					// where it meets them
					row[cx - passRect.x0] = (levelIndex[i] >= level && platformIndex[i] < 0) || (rampIndex[i] >= 0 && rampTopAt(cx, cy) >= level)
						|| bridgeDeck[i] >= level ? 1 : 0;
				}
			}
			passLevelMasks.set(level, mask);
		}
		return mask;
	}

	/** A platform's cells (by its index in `platformNames`) at `level` or above, within the pass; null when it has none there. **/
	function platformMask(platform:Int, level:Int):Null<Array<Array<Int>>> {
		final key = level * platformNames.length + platform;
		if (passPlatformMasks.exists(key))
			return passPlatformMasks.get(key);
		final mask = gridOver(passRect);
		var any = false;
		for (cy in passRect.y0...passRect.y1) {
			final row = mask[cy - passRect.y0];
			for (cx in passRect.x0...passRect.x1) {
				final i = cy * width + cx;
				if (levelIndex[i] >= level && platformIndex[i] == platform) {
					row[cx - passRect.x0] = 1;
					any = true;
				}
			}
		}
		passPlatformMasks.set(key, any ? mask : null);
		return any ? mask : null;
	}

	/** The highest level within the pass: a level nowhere near the chunks drawn has nothing to draw in them. **/
	function highestLevel():Int {
		if (passHighest < 0) {
			var highest = 0;
			for (cy in passRect.y0...passRect.y1)
				for (cx in passRect.x0...passRect.x1) {
					final level = levelIndex[cy * width + cx];
					if (level > highest) highest = level;
				}
			passHighest = highest;
		}
		return passHighest;
	}

	/** A chunk's tiles drawn again, and its cells worked out with them. **/
	function drawChunk(c:Chunk):Void {
		c.dirty = false;
		clearChunk(c);
		columnOf = [];
		clearSides(c);
		drawTerrains(c);
		drawRises(c);
		drawLayers(c);
		mergeMetadata(c);
		c.resolved = true;
	}

	/** A chunk's cells worked out again, nothing drawn: the sides over them, then their metadata. **/
	function resolveChunk(c:Chunk):Void {
		clearSides(c);
		scanRises(c, null);
		mergeMetadata(c);
		c.resolved = true;
	}

	function clearSides(c:Chunk):Void {
		for (cy in c.rect.y0...c.rect.y1)
			for (cx in c.rect.x0...c.rect.x1) {
				sides[cy * width + cx] = 0;
				sideRises[cy * width + cx] = -1;
				sideRole[cy * width + cx] = -1;
				rampCover[cy * width + cx] = -1;
			}
	}

	/**
		The autotile positions a chunk owns, for a format: its cells, or for the corner format its
		corners from its top-left one up to, not including, the next chunk's, the map's last column
		and row of corners going to the last chunks.
	**/
	function positionsOf(c:Chunk, format:AutotileFormat):CellRect {
		return switch format {
			case Corner: {
					x0: c.rect.x0,
					y0: c.rect.y0,
					x1: c.rect.x1 == width ? width + 1 : c.rect.x1,
					y1: c.rect.y1 == height ? height + 1 : c.rect.y1,
				};
			case Cross | Blob47 | Hex64 | Connect16: c.rect;
		};
	}

	/**
		The positions of a rectangle an autotile over `mask` draws anything at: corners with a filled
		cell around them, or filled cells. Null when none, so a terrain absent from a chunk is not
		asked for at all.
	**/
	function drawnPositions(mask:Array<Array<Int>>, format:AutotileFormat, r:CellRect):Null<Array<Array<Int>>> {
		final ox = passRect.x0;
		final oy = passRect.y0;
		final where = gridOver(r);
		var any = false;
		for (cy in r.y0...r.y1) {
			final row = where[cy - oy];
			for (cx in r.x0...r.x1) {
				final drawn = switch format {
					case Corner: Autotile.getCornerIndex(mask, cx - ox, cy - oy) != 0;
					case Cross | Blob47 | Hex64 | Connect16: Autotile.isFilled(mask, cx - ox, cy - oy);
				};
				if (drawn) {
					row[cx - ox] = 1;
					any = true;
				}
			}
		}
		return any ? where : null;
	}

	function drawTerrains(c:Chunk):Void {
		// off the square grid every terrain is drawn in one pass, back to front, animated ones too
		if (grid.kind != Orthogonal) {
			drawGroundInOrder(c);
			return;
		}
		// the rows of the terrains drawn among the actors, made as the first of them draws there
		var sortedRows:Null<Map<Int, ColumnTiles>> = null;
		for (i in 0...tileset.terrains.length) {
			final terrain = tileset.terrains[i];
			if (terrain.sorted == true) {
				if (sortedRows == null)
					sortedRows = [];
				drawSortedTerrain(c, i, sortedRows);
				continue;
			}
			final frames = terrainFrames[i];
			if (frames != null) {
				final groups = new TileGroups(this, c, i);
				for (cy in c.rect.y0...c.rect.y1)
					for (cx in c.rect.x0...c.rect.x1)
						if (drawnOn(i, cy * width + cx)) {
							final f = frames[Autotile.variantAt(cx, cy, frames.length)];
							groups.add(grid.frameX(cx, cy, f.width) + terrainOffsetX[i], grid.frameY(cx, cy, f.height) + terrainOffsetY[i], f.tile);
						}
				// where it meets a terrain it has a transition from, that pair's autotile over its frames
				// (a shore drawn on the land's cells); the transition's first autotile, still
				for (ti in 0...tileset.transitions.length) {
					final t = tileset.transitions[ti];
					if (t.to != terrain.name)
						continue;
					final format = tiles.autotileFormat(t.autotiles[0]);
					final positions = positionsOf(c, format);
					final where = withoutJoined(meetingPositions(i, transitionFrom[ti], format, positions, transitionIgnored[ti]), i, format, positions);
					if (where != null)
						partOf(c, i).addChild(transitionGroup(ti, t.autotiles[0], autotileMask(i, format), where, i));
				}
				continue;
			}
			if (terrain.autotiles.length == 0)
				continue;
			final format = tiles.autotileFormat(terrain.autotiles[0]);
			final mask = autotileMask(i, format);
			final ownWhere = withoutJoined(drawnPositions(drawMask(i, mask), format, positionsOf(c, format)), i, format, positionsOf(c, format));
			if (ownWhere == null)
				continue; // none of the terrain near this chunk
			// The terrain's own autotile over its cells and those of the terrains above it; then,
			// where it meets a terrain it has a transition from, that pair's autotile over the
			// meeting positions. An animated terrain has one of each a frame; the meeting positions
			// depend on the autotile's format alone, so they are found once a format, not once a frame.
			// A transition with `ignore:` is indexed over a mask its ignored terrains' cells are in too.
			final transitionIndices = [for (ti in 0...tileset.transitions.length) if (tileset.transitions[ti].to == terrain.name) ti];
			final transitions = [for (ti in transitionIndices) tileset.transitions[ti]];
			final meeting:Array<Array<Null<Array<Array<Int>>>>> = [for (_ in transitions) [for (_ in 0...FORMAT_COUNT) null]];
			final meetingFound:Array<Array<Bool>> = [for (_ in transitions) [for (_ in 0...FORMAT_COUNT) false]];
			final frameGroups:Array<h2d.Object> = [];
			for (k in 0...terrain.autotiles.length) {
				final ownGroup = autotileGroup(terrain.autotiles[k], mask, ownWhere, passRect.x0, passRect.y0, i);
				if (transitions.length == 0) {
					frameGroups.push(ownGroup);
					continue;
				}
				final frame = new h2d.Object();
				frame.addChild(ownGroup);
				for (ti in 0...transitions.length) {
					final tIndex = transitionIndices[ti];
					final autotile = transitions[ti].autotiles[k];
					final format = tiles.autotileFormat(autotile);
					final fi = Type.enumIndex(format);
					if (!meetingFound[ti][fi]) {
						final positions = positionsOf(c, format);
						meeting[ti][fi] = withoutJoined(meetingPositions(i, transitionFrom[tIndex], format, positions, transitionIgnored[tIndex]), i, format,
							positions);
						meetingFound[ti][fi] = true;
					}
					final where = meeting[ti][fi];
					if (where != null)
						frame.addChild(transitionGroup(tIndex, autotile, mask, where, i));
				}
				frameGroups.push(frame);
			}
			final part = partOf(c, i);
			for (g in frameGroups)
				part.addChild(g);
			if (frameGroups.length > 1) {
				showFrame(frameGroups, animClocks[i].index);
				c.animated.push({terrain: i, frames: frameGroups});
			}
		}
	}

	/**
		A terrain drawn among the actors (`draw: sorted`), on the square grid: each row of the chunk's
		positions (cells, or the corners of the corner format) one object among them (`sortedRowAt`),
		holding what the terrain draws there: its own autotile, its transitions' over it, an animated
		terrain's frames shown in turn; or its cells' variants. Every sorted terrain of a row draws into
		the one object, bottom first, so they keep the tileset's order whatever the sort does. A row's
		autotiles are indexed over the whole pass's mask and drawn at that row's positions alone.
	**/
	function drawSortedTerrain(c:Chunk, i:Int, rows:Map<Int, ColumnTiles>):Void {
		final terrain = tileset.terrains[i];
		final frames = terrainFrames[i];
		if (frames != null) {
			for (cy in c.rect.y0...c.rect.y1)
				for (cx in c.rect.x0...c.rect.x1)
					if (drawnOn(i, cy * width + cx)) {
						final f = frames[Autotile.variantAt(cx, cy, frames.length)];
						sortedRowAt(c, rows, cy, false).add(grid.frameX(cx, cy, f.width) + terrainOffsetX[i], grid.frameY(cx, cy, f.height) + terrainOffsetY[i], f.tile);
					}
			return;
		}
		if (terrain.autotiles.length == 0)
			return;
		final format = tiles.autotileFormat(terrain.autotiles[0]);
		final mask = autotileMask(i, format);
		final positions = positionsOf(c, format);
		final ownWhere = withoutJoined(drawnPositions(drawMask(i, mask), format, positions), i, format, positions);
		if (ownWhere == null)
			return;
		// where it meets the terrains it has a transition from, found once for the chunk as `drawTerrains` does
		final transitionIndices = [for (ti in 0...tileset.transitions.length) if (tileset.transitions[ti].to == terrain.name) ti];
		final meeting:Array<Null<Array<Array<Int>>>> = [
			for (ti in transitionIndices) {
				final format = tiles.autotileFormat(tileset.transitions[ti].autotiles[0]);
				final positions = positionsOf(c, format);
				withoutJoined(meetingPositions(i, transitionFrom[ti], format, positions, transitionIgnored[ti]), i, format, positions);
			}
		];
		final count = terrain.autotiles.length;
		for (cy in positions.y0...positions.y1) {
			final own = rowOnly(ownWhere, cy);
			if (own == null)
				continue;
			final frameObjects:Array<h2d.Object> = [];
			for (k in 0...count) {
				final frame = new h2d.Object();
				frame.addChild(autotileGroup(terrain.autotiles[k], mask, own, passRect.x0, passRect.y0, i));
				for (n in 0...transitionIndices.length) {
					final where = meeting[n];
					final meets = where != null ? rowOnly(where, cy) : null;
					if (meets != null) {
						final tIndex = transitionIndices[n];
						frame.addChild(transitionGroup(tIndex, tileset.transitions[tIndex].autotiles[k], mask, meets, i));
					}
				}
				frameObjects.push(frame);
			}
			final row = sortedRowAt(c, rows, cy, format == Corner);
			for (frame in frameObjects)
				row.addObject(frame);
			if (count > 1)
				animate(c, i, frameObjects);
		}
	}

	/**
		The object a row of positions of the sorted terrains is drawn in, made as it is first asked for:
		among the actors, sorted by the bottom of the boxes its tiles are laid on (a cell's; a corner's,
		half a cell lower than its corner), less half a pixel, so an actor whose feet are in the row or
		above it is drawn before it, and one on its bottom line or below after it. The tileset's
		`tileOffset` moves the tiles, not this.
	**/
	function sortedRowAt(c:Chunk, rows:Map<Int, ColumnTiles>, cy:Int, corner:Bool):ColumnTiles {
		final key = cy * 2 + (corner ? 0 : 1);
		var row = rows.get(key);
		if (row == null) {
			final top = corner ? grid.cornerY(0, cy) : grid.pixelY(0, cy);
			row = new ColumnTiles(this, c, top + grid.tileHeight - 0.5);
			row.object.visible = c.shown;
			actors.add(row.object, 0);
			c.objects.push(row.object);
			rows.set(key, row);
		}
		return row;
	}

	/**
		Positions of one row of a pass's grid (`where`, the pass rectangle's corner its `[0][0]`): the
		rows above it empty and the row itself shared, not copied; null when nothing is set in it.
	**/
	function rowOnly(where:Array<Array<Int>>, cy:Int):Null<Array<Array<Int>>> {
		final index = cy - passRect.y0;
		if (index < 0 || index >= where.length)
			return null;
		final row = where[index];
		var any = false;
		for (v in row)
			if (v != 0) {
				any = true;
				break;
			}
		if (!any)
			return null;
		final rows:Array<Array<Int>> = [for (_ in 0...index) EMPTY_ROW];
		rows.push(row);
		return rows;
	}

	/**
		The terrains off the square grid, in one pass and back to front: row by row (on flat hexes the
		row's columns not pushed, then the pushed ones, which are lower), each position's terrains
		bottom first, a transition's tile right after its terrain's. A frame taller than its cell (a
		block with its side, a hex with its edge) then covers the cells behind it and is covered by
		those in front, whichever terrain each is; drawn a terrain a pass, as on the square grid, a
		terrain above would cover the cells in front of it. Under a cell of a `cells:` terrain no
		terrain below is drawn: its frame is the whole cell, as the one below would be. An animated
		terrain is drawn in its place in the order too: from its first tile on, a run of an object a
		frame shown in turn, the still tiles after it in every frame of it (`OrderedTiles`).
	**/
	function drawGroundInOrder(c:Chunk):Void {
		final plans = groundPlans(c);
		chunkPlans = plans;
		if (plans.length == 0)
			return;
		// every chunk's ground in one pass, so they keep the chunks' order whatever terrains each has
		final groups = new TileGroups(this, c, 0);
		final flatHex = grid.kind == Hex && !grid.pointy;
		final lifting = lift > 0 && def.levels.length > 0;
		// a raised hex's side reaches into the cells behind it, which may be in the chunk on either
		// side: every chunk's rows (half rows on flat hexes) drawn in the map's order
		final byHalfRows = grid.kind == Hex && lifting;
		final lastRow = c.rect.y1 == height ? height + 1 : c.rect.y1;
		// a corner format's positions reach a column past the map's last
		final lastColumn = c.rect.x1 == width ? width + 1 : c.rect.x1;
		final cells = c.rect;
		final corners = positionsOf(c, Corner);
		// position by position, each one's terrains bottom first: a cell's neighbour along its row
		// is in front of it on the isometric grid, so a row's terrains a pass would draw a terrain
		// over the cells in front of it
		for (cy in c.rect.y0...lastRow)
			for (half in 0...(flatHex ? 2 : 1)) {
				if (byHalfRows)
					groups.startHalfRow(halfRowKey(c, cy, half));
				for (cx in c.rect.x0...lastColumn) {
					if (flatHex && grid.pushed(cx) != (half == 1))
						continue;
					for (plan in plans) {
						final corner = plan.format == Corner;
						final r = corner ? corners : cells;
						if (cy >= r.y1 || cx >= r.x1)
							continue;
						if (!corner && liftedAt(cx, cy))
							continue; // a raised cell is drawn with its column, among the actors
						emitGround(plan, cx, cy, groups, 0);
					}
					if (cx < cells.x1 && cy < cells.y1) {
						// a raised cell's lowest level of side, in its place: the cells in front cover
						// what of it reaches past the cell
						if (lifting && liftedAt(cx, cy))
							emitSides(cx, cy, 0, 1, groups);
						emitStandingBelow(cx, cy, groups);
					}
				}
			}
		if (lifting)
			drawColumns(c, plans);
	}

	/**
		The raised cells of a chunk, drawn lifted. Each cell's side, from the level of the neighbour
		in front of it up to its own, a rise's piece a level (`span` frames from the top down, the
		last again below them; with `foot: yes` the last on the lowest band, `liftedFrame`), and on it the cell's terrains lifted by its level. The lowest level of
		its side is drawn with the ground, back to front, where what stands in front covers what of it
		reaches past its cell; the rest, its top and the layers' cells on it (`drawLayers`) are a
		column among the actors, sorted by the middle of the cell on the ground less half a pixel, so
		it is in front of what stands behind the cell, behind what stands in front of it, and under
		what stands on it, an actor on it giving its feet on the ground (`centerOf`) and drawing
		itself `liftAt` higher.
	**/
	function drawColumns(c:Chunk, plans:Array<GroundPlan>):Void {
		columnOf = [];
		for (cy in c.rect.y0...c.rect.y1)
			for (cx in c.rect.x0...c.rect.x1) {
				if (!liftedAt(cx, cy))
					continue;
				final level = levelIndex[cy * width + cx];
				final column = columnAt(c, cx, cy);
				emitSides(cx, cy, 1, level, column);
				for (plan in plans)
					if (plan.format != Corner)
						emitGround(plan, cx, cy, column, level * lift);
			}
	}

	/** Where a raised cell's column sorts among the actors: the cell's middle on the ground, less half a pixel. **/
	inline function columnSortY(cx:Int, cy:Int):Float {
		return grid.pixelY(cx, cy) + grid.tileHeight / 2 - 0.5;
	}

	/**
		The column a raised cell's tiles are drawn on, among the actors: the cell's own, made as it is
		first asked for. A chunk asking for the column of a cell of another chunk (a lifted corner
		tile whose front cell is there) gets one of its own, sorted right after that cell's.
	**/
	function columnAt(c:Chunk, cx:Int, cy:Int):ColumnTiles {
		final i = cy * width + cx;
		var column = columnOf.get(i);
		if (column == null) {
			final own = cx >= c.rect.x0 && cx < c.rect.x1 && cy >= c.rect.y0 && cy < c.rect.y1;
			column = new ColumnTiles(this, c, columnSortY(cx, cy) + (own ? 0 : 0.125));
			column.object.visible = c.shown;
			actors.add(column.object, 0);
			c.objects.push(column.object);
			columnOf.set(i, column);
		}
		return column;
	}

	/**
		How many levels a raised cell's side drops toward a direction (`TileGrid.towardDirection`; -1,
		`down`: to the lowest of the neighbours `below()` gives), the map's edge counting as level 0;
		0 where it stands no higher.
	**/
	function dropToward(cx:Int, cy:Int, direction:Int):Int {
		final level = levelIndex[cy * width + cx];
		var lowest = level;
		inline function look(d:Int) {
			final nx = grid.neighbourX(cx, cy, d);
			final ny = grid.neighbourY(cx, cy, d);
			final n = inside(nx, ny) ? levelIndex[ny * width + nx] : 0;
			if (n < lowest) lowest = n;
		}
		if (direction < 0)
			for (b in grid.below())
				look(b);
		else
			look(direction);
		return level - lowest;
	}

	/**
		Which of the tileset's rises draws a raised cell's side toward the side faced `toward` (by its
		index in `towardNames`), lifted, at the level of side `band` (the piece from `band` up to `band +
		1`); -1 for none there.
	**/
	function liftedRiseAt(cx:Int, cy:Int, toward:Int, band:Int):Int {
		if (!inside(cx, cy))
			return -1;
		final level = levelIndex[cy * width + cx];
		final drop = dropToward(cx, cy, grid.towardDirection(towardNames[toward]));
		return drop > 0 && band < level && band >= level - drop ? riseOf(cy * width + cx, toward, drop) : -1;
	}

	/**
		A raised cell's side pieces for the levels `from` up to, not including, `to` (bottom first),
		toward each face the tileset draws a side toward: `down` every face below at once, from the
		lowest neighbour there (the map's edge counting as level 0), or one face (`se`, `sw`, `s`),
		its piece against that face's side of the cell (`TileGrid.faceX`). The piece is the run's
		`left` or `right` end, or `single`, where the rise names them (`liftedPiece`). Where a layer's
		cell drawn in the side's place (`draw: side`) covers the cell, no face's piece is drawn: the
		cells anchored here are drawn in their place instead (`emitSideCells`).
	**/
	function emitSides(cx:Int, cy:Int, from:Int, to:Int, sink:TileSink):Void {
		final i = cy * width + cx;
		final level = levelIndex[i];
		if (to > level) to = level;
		if (from >= to)
			return;
		if (hasSideCells && sideCellOver(i)) {
			emitSideCells(cx, cy, from, to, sink);
			return;
		}
		for (k in from...to)
			for (ti in 0...towardNames.length) {
				final d = grid.towardDirection(towardNames[ti]);
				final drop = dropToward(cx, cy, d);
				if (drop <= 0 || k < level - drop)
					continue;
				final r = riseOf(i, ti, drop);
				if (r < 0)
					continue;
				final frames = pieceFramesOf(liftedPiece(cx, cy, ti, d, r, k));
				final j = level - 1 - k;
				final f = frames[liftedFrame(j, drop, frames.length, tileset.rises[r].foot == true)];
				final x = d < 0 ? grid.frameX(cx, cy, f.width) : grid.faceX(cx, cy, d, f.width);
				sink.add(x, grid.frameY(cx, cy, f.height) - k * lift, f.tile);
			}
	}

	/**
		Which of a lifted side piece's `count` frames is drawn on band `j` from the top of a side `drop`
		levels high: the frames from the top down, the last again below them; with `foot` the last
		frame on the lowest band (where the side meets the ground in front), the ones before it above.
	**/
	static inline function liftedFrame(j:Int, drop:Int, count:Int, foot:Bool):Int {
		if (foot && count > 1)
			return j >= drop - 1 ? count - 1 : (j < count - 2 ? j : count - 2);
		return j < count ? j : count - 1;
	}

	/** Whether a layer's cell drawn in place of a rise's side (`draw: side`) covers a cell (by its index): its own, or an object's of several cells. **/
	function sideCellOver(i:Int):Bool {
		for (li in 0...covers.length) {
			final anchor = covers[li][i];
			if (anchor >= 0 && entryAt(li, anchor).draw == "side")
				return true;
		}
		return false;
	}

	/**
		How many levels a raised cell's side drops on a lifted map, where the tileset draws one: the most
		toward any side it faces (`noteLiftedSides`' answer); 0 where it shows no side.
	**/
	function liftedDrop(cx:Int, cy:Int):Int {
		final i = cy * width + cx;
		if (levelIndex[i] <= 0)
			return 0;
		var most = 0;
		for (ti in 0...towardNames.length) {
			final drop = dropToward(cx, cy, grid.towardDirection(towardNames[ti]));
			if (drop > most && riseOf(i, ti, drop) >= 0)
				most = drop;
		}
		return most;
	}

	/**
		The layers' cells drawn in place of a raised cell's side (`draw: side`) anchored at it, for the
		levels of side `from` up to, not including, `to`: a piece a level, as a rise's side is (the
		cell's frames from the top down, the last again below them), standing on the cell (an object
		of several cells on its footprint's box), whole, where the side's pieces of every face would be.
		Nothing where the cell shows no side: `drawLayers` draws it then, as an `under` cell.
	**/
	function emitSideCells(cx:Int, cy:Int, from:Int, to:Int, sink:TileSink):Void {
		final i = cy * width + cx;
		final level = levelIndex[i];
		final drop = liftedDrop(cx, cy);
		if (drop <= 0)
			return;
		final lowest = level - drop;
		if (from < lowest) from = lowest;
		for (li in 0...layerCell.length) {
			final e = layerCell[li][i];
			if (e < 0)
				continue;
			final entry = layerEntries[li][e];
			if (entry.draw != "side")
				continue;
			final cell = entry.cell;
			final w = cell != null && cell.width != null ? cell.width : 1;
			final h = cell != null && cell.height != null ? cell.height : 1;
			final x0 = cx - entry.anchorX;
			final y0 = cy - entry.anchorY;
			final box = grid.bounds(x0, y0, x0 + w, y0 + h, scratchBounds);
			final boxX = box.xMin;
			final boxY = box.yMin;
			final boxW = box.width;
			final boxH = box.height;
			final frames = entry.frames;
			for (k in from...to) {
				final j = level - 1 - k;
				final f = frames[j < frames.length ? j : frames.length - 1];
				sink.add(grid.frameLeft(boxX, f.width, boxW), grid.frameTop(boxY, f.height, boxH) - k * lift, f.tile);
			}
		}
	}

	/**
		The piece of a raised cell's side toward a face, as `sidePiece` picks one on the square grid:
		its run's ends, a side one cell long, or its middle (several taken in turn along the run). On
		the isometric grid a run goes along the screen: an `se` face's along its column (cy), an `sw`
		face's along its row (cx), and the front of `down` (both faces in one piece) along the cells'
		fronts, the `sw` faces up to the corner and the `se` faces from it; `left` is its end on the
		left of the screen, `right` on the right. On the hex grid every face's run follows the cells'
		lower outline (`hexRunNeighbour`), whose faces zigzag. A run is a level of side's (`band`, the
		piece from `band` up to `band + 1`; -1, the cell's top one): the outline is that of the cells
		standing higher than the band, and a neighbour goes on with the run where its side has a piece
		at that band drawn by the same rise. So a cell two up beside one up continues its neighbour's
		run in its lower piece and ends its own in its upper one.
	**/
	function liftedPiece(cx:Int, cy:Int, toward:Int, direction:Int, index:Int, band:Int = -1):String {
		final rise = tileset.rises[index];
		if (grid.kind == Orthogonal || (rise.left == null && rise.right == null && rise.single == null && rise.sides.length < 2))
			return rise.sides[0];
		final k = band >= 0 ? band : levelIndex[cy * width + cx] - 1;
		final p = scratchCell;
		inline function goesOn(x:Int, y:Int):Bool
			return liftedRiseAt(x, y, toward, k) == index;
		runNeighbour(cx, cy, direction, -1, k, p);
		var before = goesOn(p.x, p.y);
		runNeighbour(cx, cy, direction, 1, k, p);
		var after = goesOn(p.x, p.y);
		// how far along the run, from its left end: each step left moves left on screen (or, on a flat
		// hex, straight down), so the walk ends; the map's size bounds it all the same
		var along = 0;
		if (before && rise.sides.length > 1) {
			var x = cx, y = cy;
			final most = width * height;
			while (along < most) {
				runNeighbour(x, y, direction, -1, k, p);
				if (!goesOn(p.x, p.y))
					break;
				x = p.x;
				y = p.y;
				along++;
			}
		}
		// one face's run: where it stops but the outline goes on (into the cell's own next face, or in a
		// corner turned away into a higher cell's face) its end does not show, so no end is drawn there
		if (direction >= 0) {
			if (!before)
				before = faceGoesOn(cx, cy, direction, -1, k);
			if (!after)
				after = faceGoesOn(cx, cy, direction, 1, k);
		}
		return sidePiece(rise, riseLefts[index], riseRights[index], before, after, along, after ? 1 : 0);
	}

	/**
		Whether a raised cell's lower outline goes on past the end of one face (`direction`, one of
		`TileGrid.below()`) to the left on screen (`way` -1) or the right (1), at the level of side `band`,
		so that end does not show: into the cell's own next face where that is drawn (a corner toward
		the viewer), or past its outermost face into the face of a cell standing higher where that is
		drawn (a corner turned away: on the isometric grid the cell beside it on screen, on the hex grid
		the next along the outline, `hexRunNeighbour`). False where the end stands out over lower
		ground, meets a higher cell in front of its next face, or the face it meets has no rise to draw
		it (a tileset with one face's rise alone).
	**/
	function faceGoesOn(cx:Int, cy:Int, direction:Int, way:Int, band:Int):Bool {
		final faces = grid.below();
		final next = faces.indexOf(direction) - way;
		if (next >= 0 && next < faces.length)
			return faceDrawn(cx, cy, faces[next], band);
		if (grid.kind == Isometric)
			return way < 0 ? higherThan(cx - 1, cy + 1, band) && faceDrawn(cx - 1, cy + 1, 2, band)
				: higherThan(cx + 1, cy - 1, band) && faceDrawn(cx + 1, cy - 1, 4, band);
		final p = scratchFace;
		hexRunNeighbour(cx, cy, way, band, p);
		if (p.x < 0 || !higherThan(p.x, p.y, band))
			return false;
		// the face of it the outline goes on along: a pointy hex's sw going right, se going left; a flat hex's s
		return faceDrawn(p.x, p.y, grid.pointy ? (way > 0 ? 3 : 2) : 3, band);
	}

	inline function higherThan(x:Int, y:Int, band:Int):Bool
		return inside(x, y) && levelIndex[y * width + x] > band;

	/**
		Whether a raised cell's face toward `direction` (one of `TileGrid.below()`) is drawn at the level
		of side `band`: the neighbour there no higher than the band, and a rise toward that face (or
		`down`) drawing the cell's side there.
	**/
	function faceDrawn(cx:Int, cy:Int, direction:Int, band:Int):Bool {
		if (higherThan(grid.neighbourX(cx, cy, direction), grid.neighbourY(cx, cy, direction), band))
			return false;
		for (ti in 0...towardNames.length) {
			final d = grid.towardDirection(towardNames[ti]);
			if ((d == direction || d < 0) && liftedRiseAt(cx, cy, ti, band) >= 0)
				return true;
		}
		return false;
	}

	/**
		The cell beside a raised cell along its side's run, on the isometric grid: to the left on screen
		(`way` -1) or to the right (1). An `se` face's run goes along cy, an `sw` face's along cx; the
		front of `down` goes left along the `sw` faces where its `sw` face shows (else along the `se`
		ones) and right along the `se` faces where its `se` face shows (else along the `sw` ones); a
		face shows at the level of side `band` where the neighbour there stands no higher than it.
		Past the end of a front face that shows, the cell beside it on screen (`cx - 1, cy + 1` to the
		left, `cx + 1, cy - 1` to the right) standing higher goes on: its front turns away from this
		one's in a corner, so neither ends there.
	**/
	function runNeighbour(cx:Int, cy:Int, direction:Int, way:Int, band:Int, out:h2d.col.IPoint):Void {
		if (grid.kind == Hex) {
			hexRunNeighbour(cx, cy, way, band, out);
			return;
		}
		var alongX = direction == 4;
		if (direction < 0) {
			// down: whether each front face shows, its neighbour lower
			inline function lower(x:Int, y:Int):Bool
				return !inside(x, y) || levelIndex[y * width + x] <= band;
			alongX = way < 0 ? lower(cx, cy + 1) : !lower(cx + 1, cy);
			// past the end of a face that shows, the cell beside it on screen standing higher: its
			// front goes on from this one's in a corner turned away (no end there)
			if (way < 0 && alongX && !lower(cx - 1, cy + 1)) {
				out.set(cx - 1, cy + 1);
				return;
			}
			if (way > 0 && !alongX && !lower(cx + 1, cy - 1)) {
				out.set(cx + 1, cy - 1);
				return;
			}
		}
		if (alongX)
			out.set(cx + way, cy);
		else
			out.set(cx, cy - way);
	}

	/**
		The next cell along a raised cell's lower outline on the hex grid, to the left on screen (`way`
		-1) or to the right (1), whatever face the run is of: the outline walked past the cell's last
		face that shows on that side at the level of side `band` (the neighbour below it no higher than
		`band`, the map's edge counting as lower). Past its outermost face (se going right, sw going
		left) the outline goes on along the next cell's faces: on a pointy hex the cell beside it (e, w)
		when that stands higher, else up its upright side, where the run ends (the face's end stands out
		over the lower ground beside it: none, `out` set to -1, -1); on a flat hex the one above (ne,
		nw). Past an inner face (a pointy hex's se hidden, a flat hex's s or se) the cell in front of
		the hidden face goes on: the face above an upright side goes on down to the face below it,
		its end hidden behind that cell's top.
	**/
	function hexRunNeighbour(cx:Int, cy:Int, way:Int, band:Int, out:h2d.col.IPoint):Void {
		inline function lower(d:Int):Bool {
			final nx = grid.neighbourX(cx, cy, d);
			final ny = grid.neighbourY(cx, cy, d);
			return !inside(nx, ny) || levelIndex[ny * width + nx] <= band;
		}
		// the faces below, right to left: pointy se 2, sw 3; flat se 2, s 3, sw 4
		final first = 2;
		final last = grid.pointy ? 3 : 4;
		var next:Int;
		if (way > 0) {
			var d = first;
			while (d < last && !lower(d))
				d++;
			// the outermost face shows (or none but the last): past its right end
			// (pointy: e 1, else none; flat: ne 1)
			next = d == first && lower(first) ? (grid.pointy ? (!lower(1) ? 1 : -1) : 1) : d - 1;
		} else {
			var d = last;
			while (d > first && !lower(d))
				d--;
			// (pointy: w 4, else none; flat: nw 5)
			next = d == last && lower(last) ? (grid.pointy ? (!lower(4) ? 4 : -1) : 5) : d + 1;
		}
		if (next < 0) {
			// a pointy hex's face whose outline goes on up its upright side, past lower ground: its
			// end stands out over that ground, so the run ends there (the face above, behind this
			// cell's top, still goes on down to it)
			out.set(-1, -1);
			return;
		}
		out.set(grid.neighbourX(cx, cy, next), grid.neighbourY(cx, cy, next));
	}

	/**
		The sides of a chunk's raised cells as `sideAt` reads them, nothing drawn: a lifted map draws a
		raised cell's side on the cell itself, so the cell has it, the most levels it drops toward any
		face and the rise that draws that (the first of the tileset's sides faced, on a tie), whose
		metadata the cell takes.
	**/
	function noteLiftedSides(c:Chunk):Void {
		for (cy in c.rect.y0...c.rect.y1)
			for (cx in c.rect.x0...c.rect.x1) {
				final i = cy * width + cx;
				if (levelIndex[i] <= 0)
					continue;
				for (ti in 0...towardNames.length) {
					final drop = dropToward(cx, cy, grid.towardDirection(towardNames[ti]));
					if (drop <= sides[i])
						continue;
					final r = riseOf(i, ti, drop);
					if (r < 0)
						continue;
					sides[i] = drop;
					sideRises[i] = r;
					sideRole[i] = -1;
				}
			}
	}

	/**
		The levels' edges and the platforms' tops of a chunk on a lifted map: each drawn on the raised
		cells' tops at their level, in their columns. A level's edge is drawn along its rim on the cells
		of that level (a cell higher up shows its own level's), a platform's top over its cells of that
		level; a corner tile, which four cells share, at the highest level around it, on the column of
		the front one of that level.
	**/
	function drawLiftedTops(c:Chunk):Void {
		final highest = highestLevel();
		for (level in 1...highest + 1) {
			final mask = levelMask(level);
			for (name in edgeNames) {
				final format = tiles.autotileFormat(name);
				final where = rimPositions(mask, name, format, positionsOf(c, format));
				if (where != null)
					liftedAutotile(c, name, format, mask, where, level, -1);
			}
		}
		for (platform in tileset.platforms) {
			final edge = platform.edge;
			final pi = platformNames.indexOf(platform.name);
			if (edge == null || pi < 0)
				continue;
			final format = tiles.autotileFormat(edge);
			for (level in 1...highest + 1) {
				final mask = platformMask(pi, level);
				if (mask == null)
					continue;
				final where = drawnPositions(mask, format, positionsOf(c, format));
				if (where != null)
					liftedAutotile(c, edge, format, mask, where, level, pi);
			}
		}
	}

	/**
		An autotile over a level's (or a platform's, `platform` its index, -1 the ground's) mask drawn
		lifted at that level, on the columns of the cells of that level, at the positions `where` has.
	**/
	function liftedAutotile(c:Chunk, name:String, format:AutotileFormat, mask:Array<Array<Int>>, where:Array<Array<Int>>, level:Int, platform:Int):Void {
		final r = positionsOf(c, format);
		final ox = passRect.x0;
		final oy = passRect.y0;
		inline function ofLevel(x:Int, y:Int):Bool
			return inside(x, y) && levelIndex[y * width + x] == level && platformIndex[y * width + x] == platform;
		for (cy in r.y0...r.y1)
			for (cx in r.x0...r.x1) {
				if (!Autotile.isFilled(where, cx - ox, cy - oy))
					continue;
				var x = cx, y = cy;
				if (format == Corner) {
					// the four cells about the corner, the front one first: drawn at the highest level there
					var top = 0;
					for (dy in -1...1)
						for (dx in -1...1)
							if (inside(cx + dx, cy + dy) && levelIndex[(cy + dy) * width + cx + dx] > top) top = levelIndex[(cy + dy) * width + cx + dx];
					if (top != level)
						continue;
					var found = false;
					for (n in 0...4)
						if (ofLevel(cx - (n & 1), cy - (n >> 1))) {
							x = cx - (n & 1);
							y = cy - (n >> 1);
							found = true;
							break;
						}
					if (!found)
						continue;
				} else if (!ofLevel(cx, cy))
					continue;
				placeAutotileTile(name, format, mask, cx, cy, columnAt(c, x, y), level * lift, -1, -1);
			}
	}

	/** What `drawGroundInOrder` draws of each terrain, bottom first; those not near the chunk left out. **/
	function groundPlans(c:Chunk):Array<GroundPlan> {
		final plans:Array<GroundPlan> = [];
		for (i in 0...tileset.terrains.length) {
			final terrain = tileset.terrains[i];
			final frames = terrainFrames[i];
			if (frames != null) {
				// a `cells:` ground's transitions are drawn over its frame, on its own cells (a shore on land)
				final transitions:Array<GroundTransition> = [];
				for (ti in 0...tileset.transitions.length) {
					final t = tileset.transitions[ti];
					if (t.to == terrain.name) {
						final tf = tiles.autotileFormat(t.autotiles[0]);
						final meeting = withoutJoined(meetingPositions(i, transitionFrom[ti], tf, positionsOf(c, tf), transitionIgnored[ti]), i, tf, positionsOf(c, tf));
						if (meeting != null)
							transitions.push({autotiles: [t.autotiles[0]], format: tf, where: meeting, mask: transitionMask(ti, autotileMask(i, tf)), ringed: ignoresNone(ti)});
					}
				}
				plans.push({terrain: i, frames: frames, autotiles: [], format: Blob47, mask: null, where: null, transitions: transitions});
				continue;
			}
			if (terrain.autotiles.length == 0)
				continue;
			final autotile = terrain.autotiles[0];
			final format = tiles.autotileFormat(autotile);
			final mask = autotileMask(i, format);
			if (format != Hex64 && grid.kind == Hex)
				throw BuilderError.of('tilemap $mapName: terrain ' + terrain.name + ': autotile $autotile is of the ' + Std.string(format).toLowerCase() + ' format, which reads a square cell\'s neighbours; on hex cells a hex64 autotile reads the 6 sides',
					"tilemap_grid");
			// not where a layer cell counts as the terrain in place of a cell of its own (`countsAs:`)
			final where = withoutJoined(drawnPositions(drawMask(i, mask), format, positionsOf(c, format)), i, format, positionsOf(c, format));
			if (where == null)
				continue;
			final transitions:Array<GroundTransition> = [];
			for (ti in 0...tileset.transitions.length) {
				final t = tileset.transitions[ti];
				if (t.to == terrain.name) {
					final tf = tiles.autotileFormat(t.autotiles[0]);
					final meeting = withoutJoined(meetingPositions(i, transitionFrom[ti], tf, positionsOf(c, tf), transitionIgnored[ti]), i, tf, positionsOf(c, tf));
					if (meeting != null)
						transitions.push({autotiles: t.autotiles, format: tf, where: meeting, mask: transitionMask(ti, mask), ringed: ignoresNone(ti)});
				}
			}
			plans.push({
				terrain: i,
				frames: null,
				autotiles: terrain.autotiles,
				format: format,
				mask: mask,
				where: where,
				transitions: transitions
			});
		}
		return plans;
	}

	/**
		A terrain's tile at a position (a cell, or a corner of the corner format), and its transitions'
		there, moved up by `up` pixels; an animated terrain's a frame each.
	**/
	function emitGround(plan:GroundPlan, cx:Int, cy:Int, groups:TileSink, up:Float):Void {
		final frames = plan.frames;
		if (frames != null) {
			final index = cy * width + cx;
			final bit = overlayBitOf[plan.terrain];
			final t = terrainIndex[index];
			// an overlay on its own cells; a ground on its own and those above it, but under a cell of
			// another `cells:` ground nothing is drawn: its frame covers the cell
			if (bit != 0 ? (overlayBits[index] & bit) == 0 : (t < plan.terrain || (t > plan.terrain && terrainFrames[t] != null)))
				return;
			final f = frames[Autotile.variantAt(cx, cy, frames.length)];
			groups.add(grid.frameX(cx, cy, f.width) + terrainOffsetX[plan.terrain], grid.frameY(cx, cy, f.height) - up + terrainOffsetY[plan.terrain], f.tile);
			for (t in plan.transitions)
				if (Autotile.isFilled(t.where, cx - passRect.x0, cy - passRect.y0))
					placeAutotileTile(t.autotiles[0], t.format, t.mask, cx, cy, groups, up, plan.terrain, -1, 1, 0, t.ringed);
			return;
		}
		final where = plan.where;
		final ox = passRect.x0;
		final oy = passRect.y0;
		if (where == null || !Autotile.isFilled(where, cx - ox, cy - oy))
			return;
		final mask:Array<Array<Int>> = cast plan.mask;
		final count = plan.autotiles.length;
		final mouth = plan.format == Hex64 ? mouthBit(plan.terrain, mask, cx, cy) : 0;
		// a still terrain's tiles go with the rest; an animated one's into a frame each (`frame` -1: still)
		for (k in 0...count) {
			final frame = count > 1 ? k : -1;
			placeAutotileTile(plan.autotiles[k], plan.format, mask, cx, cy, groups, up, plan.terrain, frame, count, mouth);
			for (t in plan.transitions)
				if (Autotile.isFilled(t.where, cx - ox, cy - oy))
					placeAutotileTile(t.autotiles[k < t.autotiles.length ? k : t.autotiles.length - 1], t.format, t.mask, cx, cy, groups, up, plan.terrain,
						frame, count, 0, t.ringed);
		}
	}

	/**
		The tile an autotile draws at a position over a pass's mask, put on the grid as `buildAutotile`
		puts it; frame `frame` of `frames` of terrain `terrain`'s animation, or a still tile (`frame` -1).
		A `ringed` mask starts a position up and left of the pass (`transitionMask` with `ignore: none`).
	**/
	function placeAutotileTile(name:String, format:AutotileFormat, mask:Array<Array<Int>>, cx:Int, cy:Int, groups:TileSink, up:Float, terrain:Int, frame:Int,
			frames = 1, mouth = 0, ringed = false):Void {
		final ox = ringed ? passRect.x0 - 1 : passRect.x0;
		final oy = ringed ? passRect.y0 - 1 : passRect.y0;
		final lx = cx - ox;
		final ly = cy - oy;
		final index = switch format {
			case Corner: Autotile.getCornerIndex(mask, lx, ly);
			case Cross: Autotile.getCrossIndex(Autotile.getNeighborMask8(mask, lx, ly));
			case Blob47: Autotile.getBlob47Index(Autotile.getNeighborMask8(mask, lx, ly));
			case Hex64: Autotile.getHexIndex(mask, lx, ly, grid, ox, oy) | mouth;
			// on the isometric grid too: N, E, S and W are the grid's, the diamond's four edges
			case Connect16: Autotile.getConnect16Index(mask, lx, ly);
		};
		if (format == Corner && index == 0)
			return;
		final tileAt = tiles.autotileTile;
		if (tileAt == null)
			throw BuilderError.of('tilemap $mapName: its tiles give no autotile tile by index, which a map off the square grid needs', "tilemap_grid");
		final f = tileAt(name, index, cx, cy);
		if (f == null)
			return;
		// a terrain's tiles (and its transitions') moved by its offset; an edge's (terrain -1) as they are
		final x = (format == Corner ? grid.frameLeft(grid.cornerX(cx, cy), f.width, grid.tileWidth) : grid.frameX(cx, cy, f.width))
			+ (terrain >= 0 ? terrainOffsetX[terrain] : 0);
		final y = (format == Corner ? grid.frameTop(grid.cornerY(cx, cy), f.height, grid.tileHeight) : grid.frameY(cx, cy, f.height)) - up
			+ (terrain >= 0 ? terrainOffsetY[terrain] : 0);
		if (frame < 0)
			groups.add(x, y, f.tile);
		else
			groups.addFrame(terrain, frames, frame, x, y, f.tile);
	}

	/**
		The side a line's end opens into water (`mouth:`), as a bit of the hex64 index; 0 for none. A cell
		with at most one neighbour in the mask, beside cells whose ground is one the terrain names, opens
		toward the one of them most nearly opposite that neighbour (any, with none), the first from the
		top on a tie.
	**/
	function mouthBit(terrain:Int, mask:Array<Array<Int>>, cx:Int, cy:Int):Int {
		final into = mouthTerrains[terrain];
		if (into.length == 0)
			return 0;
		final ox = passRect.x0;
		final oy = passRect.y0;
		var up = -1;
		var own = 0;
		for (d in 0...6)
			if (Autotile.isFilled(mask, grid.neighbourX(cx, cy, d) - ox, grid.neighbourY(cx, cy, d) - oy)) {
				own++;
				if (up < 0)
					up = d;
			}
		if (own > 1)
			return 0;
		var best = -1;
		var bestScore = -1;
		for (d in 0...6) {
			final nx = grid.neighbourX(cx, cy, d);
			final ny = grid.neighbourY(cx, cy, d);
			if (!inside(nx, ny) || !into.contains(terrainIndex[ny * width + nx]))
				continue;
			final apart = d > up ? d - up : up - d;
			final score = up < 0 ? 3 : (apart < 6 - apart ? apart : 6 - apart);
			if (score > bestScore) {
				best = d;
				bestScore = score;
			}
		}
		return best < 0 ? 0 : 1 << best;
	}

	/** Whether a cell is drawn lifted, with its column among the actors (a raised cell off the square grid). **/
	function liftedAt(cx:Int, cy:Int):Bool {
		return lift > 0 && inside(cx, cy) && levelIndex[cy * width + cx] > 0;
	}

	/**
		An autotile over a pass's mask, its tiles put on the map's grid. On the square grid the group
		is moved by the tileset's `tileOffset` as a whole (off it the grid moves each tile); drawn for
		terrain `terrain` (its own or a transition in its place), by that terrain's `offset:` too.
	**/
	function autotileGroup(name:String, mask:Array<Array<Int>>, where:Null<Array<Array<Int>>>, x0:Int, y0:Int, terrain = -1):h2d.TileGroup {
		final on = tiles.autotileOn;
		final group = if (grid.kind != Orthogonal && on != null) on(name, mask, where, x0, y0, grid) else {
			final g = tiles.autotile(name, mask, where, x0, y0);
			g.x += grid.offsetX;
			g.y += grid.offsetY;
			g;
		}
		if (terrain >= 0) {
			group.x += terrainOffsetX[terrain];
			group.y += terrainOffsetY[terrain];
		}
		return group;
	}

	/** The index of a terrain of the tileset, -1 for `none` (null, or a name it has not). **/
	function terrainIndexOf(name:Null<String>):Int {
		for (i in 0...tileset.terrains.length)
			if (tileset.terrains[i].name == name) return i;
		return -1;
	}

	/**
		The terrain legend read once a source: each overlay's bit and the bits its autotile counts as its
		own; each character's ground and set of overlays (`ground+overlay+…`), each set once, the
		empty one first.
	**/
	function readLegend():Void {
		overlayBitOf = [];
		var next = 0;
		for (t in tileset.terrains)
			overlayBitOf.push(t.over == true ? 1 << next++ : 0);
		joinBitsOf = [];
		for (i in 0...tileset.terrains.length) {
			var bits = overlayBitOf[i];
			final joins = tileset.terrains[i].joins;
			if (bits != 0 && joins != null)
				for (name in joins) {
					final j = terrainIndexOf(name);
					if (j >= 0) bits |= overlayBitOf[j];
				}
			joinBitsOf.push(bits);
		}
		mouthTerrains = [for (t in tileset.terrains) [for (name in t.mouth ?? []) terrainIndexOf(name)].filter(i -> i >= 0)];
		overlayComboBits = [0];
		legendGround = [];
		legendOverlays = [];
		for (ch => value in def.legend) {
			var ground = -1;
			var bits = 0;
			for (name in TilemapLegendTools.namesOf(value)) {
				final i = terrainIndexOf(name);
				if (i < 0)
					continue;
				if (overlayBitOf[i] != 0)
					bits |= overlayBitOf[i];
				else
					ground = i;
			}
			var combo = overlayComboBits.indexOf(bits);
			if (combo < 0) {
				combo = overlayComboBits.length;
				overlayComboBits.push(bits);
			}
			legendGround.set(ch, ground);
			legendOverlays.set(ch, combo);
		}
	}

	/** The ground a character of the terrain legend puts on its cell, -1 for none. **/
	inline function groundOfChar(ch:String):Int {
		final g = legendGround.get(ch);
		return g == null ? -1 : g;
	}

	/** The set of overlays a character of the terrain legend puts on its cell (an index of `overlayComboBits`, 0 for none). **/
	inline function overlaysOfChar(ch:String):Int {
		final c = legendOverlays.get(ch);
		return c == null ? 0 : c;
	}

	/** Whether terrain `i` is drawn on cell `index` (`cy * width + cx`): a ground on its cells and those of the ground terrains above it, an overlay on its own. **/
	inline function drawnOn(i:Int, index:Int):Bool {
		final bit = overlayBitOf[i];
		return bit != 0 ? (overlayBits[index] & bit) != 0 : terrainIndex[index] >= i;
	}

	/**
		Where terrain `i` (with the terrains above it) meets terrain `from` and nothing else, within
		a rectangle of positions: the autotile positions (corners of the corner format, cells
		otherwise) whose surrounding cells are some of each, every outside one being `from` (-1 for
		`none`, which the map's edge counts as). A terrain `ignored` says (by index, a transition's
		`ignore:`) is neither: it neither stops a position nor makes one, so a cell of `i` that touches
		`from` and an ignored terrain still meets `from`, and one with no cell of `i` (or above) about
		it does not; its last entry says the same of `none` (the map's edge and its cells of no terrain,
		`ignore: none`). Null when there is no such position.
	**/
	function meetingPositions(i:Int, from:Int, format:AutotileFormat, r:CellRect, ?ignored:Array<Bool>):Null<Array<Array<Int>>> {
		// a cell a layer cell joins a terrain on counts as that terrain, so no edge is drawn facing it
		inline function terrainAtCell(cx:Int, cy:Int):Int
			return inside(cx, cy) ? countedAs(cy * width + cx) : -1;
		final ox = passRect.x0;
		final oy = passRect.y0;
		final where = gridOver(r);
		var any = false;
		// the cells around a position: the four about a corner, the nine about a cell
		final corner = format == Corner;
		final hexGrid = grid.kind == Hex;
		final d0 = -1;
		final d1 = corner ? 1 : 2;
		for (cy in r.y0...r.y1) {
			final row = where[cy - oy];
			for (cx in r.x0...r.x1) {
				if (!corner && terrainAtCell(cx, cy) < i)
					continue;
				var insideCount = 0;
				var outsideCount = 0;
				var other = false;
				inline function count(t:Int) {
					if (t >= i)
						insideCount++;
					else if (t == from)
						outsideCount++;
					else if (ignored == null || !ignored[t < 0 ? ignored.length - 1 : t])
						other = true;
				}
				if (hexGrid && !corner) {
					// a hex and its six neighbours
					count(terrainAtCell(cx, cy));
					for (d in 0...6)
						count(terrainAtCell(grid.neighbourX(cx, cy, d), grid.neighbourY(cx, cy, d)));
				} else
					for (dy in d0...d1)
						for (dx in d0...d1)
							count(terrainAtCell(cx + dx, cy + dy));
				if (!other && insideCount > 0 && outsideCount > 0) {
					row[cx - ox] = 1;
					any = true;
				}
			}
		}
		return any ? where : null;
	}

	/** The step from a cell to its neighbour, by `toward:`; one object a side, shared: read it, do not keep changing it. **/
	public static function towardStep(toward:String):TowardStep {
		return switch toward {
			case "up": STEP_UP;
			case "left": STEP_LEFT;
			case "right": STEP_RIGHT;
			default: STEP_DOWN;
		};
	}

	/** The levels' edges, the platforms' tops and the rises' sides of a chunk, the sides noted as they are drawn. **/
	function drawRises(c:Chunk):Void {
		if (def.levels.length == 0)
			return;
		// off the square grid a raised cell is lifted, its sides drawn on it (`drawColumns`), its
		// edge and a platform's top on its top
		if (lift > 0) {
			drawLiftedTops(c);
			noteLiftedSides(c);
			return;
		}
		final highest = highestLevel();
		// Every level's outline: along its rim only, so what is on the level shows; the autotile of
		// the terrain on top where the tileset has one for it, the tileset's own otherwise.
		final cuts = cutDefs.length > 0;
		for (level in 1...highest + 1) {
			final mask = levelMask(level);
			// between cuts a staircase's inner corners are the level's middle (`notchedMask`)
			final drawn = cuts ? notchedMask(level, mask) : mask;
			for (name in edgeNames) {
				final format = tiles.autotileFormat(name);
				final where = rimPositions(mask, name, format, positionsOf(c, format), level);
				// a cut's pieces and a ramp's top in the edge's place (a corner set's edge, between
				// cells, stays under them)
				if (where != null && (cuts || rampTops) && format != Corner)
					for (cy in c.rect.y0...c.rect.y1)
						for (cx in c.rect.x0...c.rect.x1)
							if (levelIndex[cy * width + cx] == level
								&& ((cuts && cutPieceAt(cx, cy) >= 0) || (rampTops && rampTopPiece(cx, cy) != null)))
								where[cy - passRect.y0][cx - passRect.x0] = 0;
				if (where != null)
					partOf(c, edgePass).addChild(autotileGroup(name, drawn, where, passRect.x0, passRect.y0));
			}
			if (cuts)
				drawCutPieces(c, level);
			if (rampTops || rampTopOverlays)
				drawRampTops(c, level);
		}
		// Every platform's top: its own autotile over all of it, on whatever terrain is under it
		for (platform in tileset.platforms) {
			final edge = platform.edge;
			final pi = platformNames.indexOf(platform.name);
			if (edge == null || pi < 0)
				continue;
			final format = tiles.autotileFormat(edge);
			for (level in 1...highest + 1) {
				final mask = platformMask(pi, level);
				if (mask == null)
					continue;
				final where = drawnPositions(mask, format, positionsOf(c, format));
				if (where != null)
					partOf(c, edgePass).addChild(autotileGroup(edge, mask, where, passRect.x0, passRect.y0));
			}
		}
		scanRises(c, new TileGroups(this, c, sidePass));
	}

	/**
		A level's mask as its edge reads it where cuts follow each other: the lower cell in the notch
		of an inner corner whose two neighbours toward a corner are cut toward it counts as filled, so
		the inner corner, on the slant's line, is drawn as the level's middle. Made once a pass a level.
	**/
	function notchedMask(level:Int, mask:Array<Array<Int>>):Array<Array<Int>> {
		final key = -1 - level;
		final known = passLevelMasks.get(key);
		if (known != null)
			return known;
		var notched:Null<Array<Array<Int>>> = null;
		for (cy in passRect.y0...passRect.y1)
			for (cx in passRect.x0...passRect.x1) {
				if (levelIndex[cy * width + cx] < level)
					continue;
				for (corner in 0...4) {
					final nx = corner == 0 || corner == 2 ? cx - 1 : cx + 1;
					final ny = corner < 2 ? cy - 1 : cy + 1;
					if (nx < passRect.x0 || nx >= passRect.x1 || ny < passRect.y0 || ny >= passRect.y1)
						continue;
					if (!inside(nx, cy) || !inside(cx, ny) || levelIndex[cy * width + nx] != level || levelIndex[ny * width + cx] != level)
						continue;
					if (cutCornerOf(nx, cy) != corner || cutCornerOf(cx, ny) != corner)
						continue;
					var rows = notched;
					if (rows == null) {
						rows = [for (row in mask) row.copy()];
						notched = rows;
					}
					rows[ny - passRect.y0][nx - passRect.x0] = 1;
				}
			}
		final result = notched != null ? notched : mask;
		passLevelMasks.set(key, result);
		return result;
	}

	/** The ramps' tops on a level's cells in a chunk, over its edge (`rampTopPiece`), and the overlays a ramp puts over them and the level beside them (`rampTopOverlaysAt`). **/
	function drawRampTops(c:Chunk, level:Int):Void {
		var groups:Null<TileGroups> = null;
		for (cy in c.rect.y0...c.rect.y1)
			for (cx in c.rect.x0...c.rect.x1) {
				if (levelIndex[cy * width + cx] != level)
					continue;
				final piece = rampTops ? rampTopPiece(cx, cy) : null;
				final overlays = rampOverlayNames;
				if (rampTopOverlays)
					rampTopOverlaysAt(cx, cy, level, overlays);
				else
					overlays.resize(0);
				if (piece == null && overlays.length == 0)
					continue;
				var g = groups;
				if (g == null) {
					g = new TileGroups(this, c, edgePass);
					groups = g;
				}
				if (piece != null) {
					final f = pieceFramesOf(piece)[0];
					g.add(grid.frameX(cx, cy, f.width), grid.frameY(cx, cy, f.height), f.tile);
				}
				for (overlay in overlays) {
					final f = pieceFramesOf(overlay)[0];
					g.add(grid.frameX(cx, cy, f.width), grid.frameY(cx, cy, f.height), f.tile);
				}
			}
	}

	/** The cut pieces of a level's cells in a chunk, over its edge. **/
	function drawCutPieces(c:Chunk, level:Int):Void {
		var groups:Null<TileGroups> = null;
		for (cy in c.rect.y0...c.rect.y1)
			for (cx in c.rect.x0...c.rect.x1) {
				if (levelIndex[cy * width + cx] != level)
					continue;
				final v = cutPieceAt(cx, cy);
				if (v < 0)
					continue;
				final at = Std.int(v / CUT_RUN);
				final def = cutDefs[Std.int(at / 4)];
				final corner = at % 4;
				final join = corner == 2 ? def.swJoin : corner == 3 ? def.seJoin : null;
				final pieces = join != null && cutJoined(cx, cy, v) ? join : cutPieces(def, corner);
				if (pieces == null)
					continue;
				final f = pieceFramesOf(pieces[v % CUT_RUN])[0];
				var g = groups;
				if (g == null) {
					g = new TileGroups(this, c, edgePass);
					groups = g;
				}
				g.add(grid.frameX(cx, cy, f.width), grid.frameY(cx, cy, f.height), f.tile);
			}
	}

	/**
		Beyond a higher cell, toward the neighbour its rise faces, the side over `span` cells: noted
		in `sides` and `sideRises` for the cells it lands on in the chunk, and drawn there into
		`groups` when given one. The higher cells looked at reach `span` outside the chunk. The cells
		are scanned along a side's run, each cell's rise looked up once, as the cell before looks
		at it to see whether its run goes on. How far along its run a cell is follows from the cell
		before; the first cell of a run the scan meets reads where the run starts from what a scan
		before noted on its line (`runAlong`), so a long cliff is not walked back along once a chunk.
	**/
	function scanRises(c:Chunk, groups:Null<TileGroups>):Void {
		if (def.levels.length == 0)
			return;
		if (lift > 0) {
			noteLiftedSides(c);
			return;
		}
		final span = maxSpan();
		// along the run, as far as a wedge of several cells reaches past its end
		final spanAlong = span > riseEnds ? span : riseEnds;
		for (ti in 0...towardNames.length) {
			final step = towardStep(towardNames[ti]);
			final dx = step.dx;
			final dy = step.dy;
			// its neighbours along the side's run, in reading order (left or above first)
			final px = dy != 0 ? 1 : 0;
			final py = dx != 0 ? 1 : 0;
			// the run's axis is the inner loop
			final alongX = px == 1;
			final a0 = alongX ? c.rect.y0 - span : c.rect.x0 - span;
			final a1 = alongX ? c.rect.y1 + span : c.rect.x1 + span;
			final b0 = alongX ? c.rect.x0 - spanAlong : c.rect.y0 - spanAlong;
			final b1 = alongX ? c.rect.x1 + spanAlong : c.rect.y1 + spanAlong;
			final lines = alongX ? height : width;
			for (a in a0...a1) {
				if (a < 0 || a >= lines)
					continue;
				final slot = ti * runStride + a;
				// the rise of the cell before, when it was scanned (`known`); and this cell's, when
				// the cell before looked it up (-2 when it did not)
				var previous = -1;
				var known = false;
				var next = -2;
				var along = 0;
				for (b in b0...b1) {
					final cx = alongX ? b : a;
					final cy = alongX ? a : b;
					if (!inside(cx, cy)) {
						known = false;
						next = -2;
						continue;
					}
					final index = next != -2 ? next : riseIndexAt(cx, cy, ti, dx, dy);
					next = -2;
					if (index < 0) {
						previous = -1;
						known = true;
						continue;
					}
					final rise = tileset.rises[index];
					if (inside(cx + px, cy + py))
						next = riseIndexAt(cx + px, cy + py, ti, dx, dy);
					final after = next == index;
					final before = known ? previous == index : inside(cx - px, cy - py) && riseIndexAt(cx - px, cy - py, ti, dx, dy) == index;
					// how far along the run the cell is, for a middle of several taken in turn or a left end
					// of several pieces (else 1 past its first cell: the left end's piece is on that alone)
					final numbered = riseNumbered[index];
					if (!before)
						along = 0;
					else if (known)
						along++;
					else
						along = numbered ? runAlong(slot, b, index, cx, cy, px, py, ti) : 1;
					if (numbered) {
						runVersion[slot] = rowsVersion;
						runIndex[slot] = index;
						runStart[slot] = b - along;
						runEnd[slot] = b;
					}
					previous = index;
					known = true;
					final levels = riseToward(cx, cy, dx, dy);
					// a run's end: round an outer corner a wedge on the cells past it, against ground
					// as high as its top the inner end piece
					var innerFirst = false;
					var innerLast = false;
					if (rise.outerLeft != null || rise.outerRight != null || rise.innerLeft != null || rise.innerRight != null
						|| rise.singleInnerLeft != null || rise.singleInnerRight != null || rise.singleInner != null) {
						// past a cut bottom corner the slant's face turns the corner: no wedge
						final cutBelow = cutDefs.length > 0 && dy == 1 ? cutCornerOf(cx, cy) : -1;
						if (!before) {
							final corner = cornerAt(cx, cy, cx - px, cy - py, dx, dy);
							if (corner == OUTER_CORNER && rise.outerLeft != null && cutBelow != 2)
								noteWedge(cx - px, cy - py, dx, dy, levelIndex[cy * width + cx], index, 0, levels);
							innerFirst = corner == INNER_CORNER;
						}
						if (!after) {
							final corner = cornerAt(cx, cy, cx + px, cy + py, dx, dy);
							if (corner == OUTER_CORNER && rise.outerRight != null && cutBelow != 3)
								noteWedge(cx + px, cy + py, dx, dy, levelIndex[cy * width + cx], index, 1, levels);
							innerLast = corner == INNER_CORNER;
						}
					}
					// ends of several pieces: how many cells of the run come after this one (as far as
					// either end reaches; 1 for any when neither has several), and whether the run's
					// first or last cell stops against higher ground, read from a cell near it
					final lefts = riseLefts[index];
					final rights = riseRights[index];
					final ends = lefts.length > rights.length ? lefts.length : rights.length;
					var ahead = after ? 1 : 0;
					if (after && ends > 1)
						while (ahead < ends && riseIndexAt(cx + px * (ahead + 1), cy + py * (ahead + 1), ti, dx, dy) == index)
							ahead++;
					if (before && along < lefts.length && rise.innerLeft != null)
						innerFirst = cornerAt(cx - px * along, cy - py * along, cx - px * (along + 1), cy - py * (along + 1), dx, dy) == INNER_CORNER;
					if (after && ahead < rights.length && rise.innerRight != null)
						innerLast = cornerAt(cx + px * ahead, cy + py * ahead, cx + px * (ahead + 1), cy + py * (ahead + 1), dx, dy) == INNER_CORNER;
					var frames:Null<Array<MapFrame>> = null;
					// drawn over the piece on each cell of the span: a flight's ends beside lower ground
					// (`outerLeft`/`outerRight`), a side's cells beside a flight (`besideLeft`/`besideRight`)
					var overLeft:Null<Array<MapFrame>> = null;
					var overRight:Null<Array<MapFrame>> = null;
					// a ramp on the first cell beyond: drawn over the side's cells in its place, its ends
					// where the ramp cells along the side end
					final ramp = rampDefs.length > 0 && inside(cx + dx, cy + dy) ? rampIndex[(cy + dy) * width + cx + dx] : -1;
					if (ramp >= 0 && groups != null) {
						final rampBefore = rampUnder(cx - px, cy - py, ramp, ti, dx, dy);
						final rampAfter = rampUnder(cx + px, cy + py, ramp, ti, dx, dy);
						final def = rampDefs[ramp];
						final end:Null<String> = rampBefore == rampAfter ? (rampBefore ? null : def.single) : rampBefore ? def.right : def.left;
						frames = pieceFramesOf(end != null ? end : def.piece);
						final high = levelIndex[cy * width + cx];
						final outerLeft = def.outerLeft;
						if (outerLeft != null && !rampBefore && lowerThan(cx - px, cy - py, high))
							overLeft = pieceFramesOf(outerLeft);
						final outerRight = def.outerRight;
						if (outerRight != null && !rampAfter && lowerThan(cx + px, cy + py, high))
							overRight = pieceFramesOf(outerRight);
					} else if (groups != null && rampDefs.length > 0) {
						final high = levelIndex[cy * width + cx];
						final onRight = rampOfSide(cx + px, cy + py, ti, dx, dy);
						if (onRight >= 0 && levelIndex[(cy + py) * width + cx + px] == high) {
							final piece = rampDefs[onRight].besideLeft;
							if (piece != null)
								overLeft = pieceFramesOf(piece);
						}
						final onLeft = rampOfSide(cx - px, cy - py, ti, dx, dy);
						if (onLeft >= 0 && levelIndex[(cy - py) * width + cx - px] == high) {
							final piece = rampDefs[onLeft].besideRight;
							if (piece != null)
								overRight = pieceFramesOf(piece);
						}
					}
					// under a cut bottom corner its faces, slanted, in the side's place
					if (ramp < 0 && groups != null && cutDefs.length > 0 && dy == 1) {
						final v = cutPieceAt(cx, cy);
						if (v >= 0) {
							final at = Std.int(v / CUT_RUN);
							final faces = cutFaces(cutDefs[Std.int(at / 4)], at % 4);
							if (faces != null)
								frames = pieceFramesOf(faces[v % CUT_RUN]);
						}
					}
					final role = risePieceCollide[index] != null ? sideRoleOf(rise, lefts.length, rights.length, before, after, along, ahead, innerFirst, innerLast) : -1;
					for (k in 0...rise.span) {
						final sx = cx + dx * (k + 1);
						final sy = cy + dy * (k + 1);
						if (!inside(sx, sy))
							break;
						if (sx < c.rect.x0 || sx >= c.rect.x1 || sy < c.rect.y0 || sy >= c.rect.y1)
							continue;
						if (ramp >= 0) {
							final i = sy * width + sx;
							if (groups != null && !(hasSideCells && sideCellOver(i))) {
								final rf = frames != null ? frames : [];
								final f = rf[k < rf.length ? k : rf.length - 1];
								groups.add(grid.frameX(sx, sy, f.width), grid.frameY(sx, sy, f.height), f.tile);
								addOverlayFrame(groups, overLeft, k, sx, sy);
								addOverlayFrame(groups, overRight, k, sx, sy);
							}
							sides[i] = levels;
							sideRises[i] = tileset.rises.length + ramp;
							sideRole[i] = -1;
							rampCover[i] = ramp;
							rampHigh[i] = levelIndex[cy * width + cx];
							rampToward[i] = ti;
							rampFrom[i] = (cy + dy) * width + cx + dx;
							continue;
						}
						// under a layer's cell drawn in the side's place (`draw: side`) the piece is not
						// drawn; the cell is, by `drawLayers`, and the run goes on past it as if whole
						if (groups != null && !(hasSideCells && sideCellOver(sy * width + sx))) {
							if (frames == null)
								frames = pieceFramesOf(sidePiece(rise, lefts, rights, before, after, along, ahead, innerFirst, innerLast));
							final f = frames[k < frames.length ? k : frames.length - 1];
							groups.add(grid.frameX(sx, sy, f.width), grid.frameY(sx, sy, f.height), f.tile);
							addOverlayFrame(groups, overLeft, k, sx, sy);
							addOverlayFrame(groups, overRight, k, sx, sy);
						}
						sides[sy * width + sx] = levels;
						sideRises[sy * width + sx] = index;
						sideRole[sy * width + sx] = role;
					}
				}
			}
		}
		drawWedges(c, groups);
		drawBridges(c, groups != null);
	}

	/**
		A chunk's bridges, over the sides: on each cell of a bridge's deck its piece (the end pieces at
		its first and last cell), the frame of its row across the bridge's width, and the bridge as
		the cell's side for its metadata (`sideRises`); below an east-west bridge's last row its
		`under:` over `span` cells, as a side is, stopping at another bridge or ground as high as the
		deck. Drawn into `groups` when given one; the cells are worked out either way.
	**/
	function drawBridges(c:Chunk, draw:Bool):Void {
		if (bridgeDefs.length == 0)
			return;
		final base = tileset.rises.length + rampDefs.length;
		// what a chunk draws of its bridges, by the line they sort at among the actors
		final lines:Map<Int, ColumnTiles> = [];
		for (cy in c.rect.y0 - bridgeSpan...c.rect.y1)
			for (cx in c.rect.x0...c.rect.x1) {
				if (!inside(cx, cy))
					continue;
				final i = cy * width + cx;
				final dir = bridgeDir[i];
				if (dir < 0)
					continue;
				final b = bridgeIndex[i];
				final def = bridgeDefs[b];
				final along = dir == 0 ? cx : cy;
				final from = bridgeFrom[i];
				final to = bridgeTo[i];
				final first = along == from && along != to;
				final last = along == to && along != from;
				if (cy >= c.rect.y0) {
					sideRises[i] = base + b;
					sideRole[i] = -1;
					if (draw) {
						final piece:Null<String> = dir == 0 ? (first && def.left != null ? def.left : last && def.right != null ? def.right : def.ew) : (first
							&& def.top != null ? def.top : last && def.bottom != null ? def.bottom : def.ns);
						if (piece != null) {
							// its row across the bridge's width: how many rows of it are above it (or to its left)
							var row = 0;
							while (dir == 0 ? sameDeck(i, cx, cy - row - 1, 0) : sameDeck(i, cx - row - 1, cy, 1))
								row++;
							final frames = pieceFramesOf(piece);
							final f = frames[row < frames.length ? row : frames.length - 1];
							bridgeTilesAt(c, lines, i).add(grid.frameX(cx, cy, f.width), grid.frameY(cx, cy, f.height), f.tile);
						}
					}
				}
				// below an east-west bridge's last row, its front: legs, arches
				final under = def.under;
				if (!draw || dir != 0 || under == null || sameDeck(i, cx, cy + 1, 0))
					continue;
				final piece:String = first && def.underLeft != null ? def.underLeft : last && def.underRight != null ? def.underRight : under;
				final frames = pieceFramesOf(piece);
				for (k in 0...def.span) {
					final sy = cy + k + 1;
					if (!inside(cx, sy))
						break;
					final j = sy * width + cx;
					if (bridgeDir[j] >= 0 || levelIndex[j] >= bridgeDeck[i])
						break;
					if (sy < c.rect.y0 || sy >= c.rect.y1)
						continue;
					final f = frames[k < frames.length ? k : frames.length - 1];
					bridgeTilesAt(c, lines, i).add(grid.frameX(cx, sy, f.width), grid.frameY(cx, sy, f.height), f.tile);
				}
			}
	}

	/**
		The line a bridge's deck cell (by its index) sorts at among the actors, less half a pixel as a
		sorted terrain's row: an east-west bridge's at the bottom of all it draws (its last row and the
		`span` cells of its `under`), so whatever is under it, on its rows or among its legs, is drawn
		before it; a north-south bridge's at the bottom of the cell's row, a row at a time.
	**/
	function bridgeSortY(i:Int):Float {
		final cx = i % width;
		var cy = Std.int(i / width);
		if (bridgeDir[i] == 0) {
			while (sameDeck(i, cx, cy + 1, 0))
				cy++;
			final def = bridgeDefs[bridgeIndex[i]];
			if (def.under != null)
				cy += def.span;
		}
		return grid.pixelY(0, cy) + grid.tileHeight - 0.5;
	}

	/** The object among the actors a chunk draws a bridge's cell (by its index) into, made as it is first asked for. **/
	function bridgeTilesAt(c:Chunk, lines:Map<Int, ColumnTiles>, i:Int):ColumnTiles {
		final sortY = bridgeSortY(i);
		final key = Std.int(sortY + 0.5);
		var tiles = lines.get(key);
		if (tiles == null) {
			tiles = new ColumnTiles(this, c, sortY);
			tiles.object.visible = c.shown;
			actors.add(tiles.object, 0);
			c.objects.push(tiles.object);
			lines.set(key, tiles);
		}
		return tiles;
	}

	/** An overlay's frame `k` of a span (its last past its frames) on cell (sx, sy), when there is one. **/
	inline function addOverlayFrame(groups:TileGroups, frames:Null<Array<MapFrame>>, k:Int, sx:Int, sy:Int):Void {
		if (frames != null && frames.length > 0) {
			final f = frames[k < frames.length ? k : frames.length - 1];
			groups.add(grid.frameX(sx, sy, f.width), grid.frameY(sx, sy, f.height), f.tile);
		}
	}

	static inline final OUTER_CORNER = 1;
	static inline final INNER_CORNER = 2;

	/**
		What is beside the end of a side's run, its higher cell (cx, cy), the cell past the end
		(bx, by): `INNER_CORNER` where the cell in front of that one, beside the side, stands as
		high as the top or higher (the face ends against its top, whatever stands at (bx, by)),
		else `OUTER_CORNER` where (bx, by) stands lower than the top (the ground falls away round
		the corner), else 0 (another rise's run goes on, or the map's edge).
	**/
	function cornerAt(cx:Int, cy:Int, bx:Int, by:Int, dx:Int, dy:Int):Int {
		if (!inside(bx, by))
			return 0;
		// a run that ends where a bridge leaves the level ends plainly: the bridge goes on over it
		if (bridgeDeck[by * width + bx] >= 0)
			return 0;
		final top = levelIndex[cy * width + cx];
		// the cell beside the side first: a face that ends against a top as high as its own has
		// that top's outline at its end, not its own, even where the cell past the end is lower; a
		// bridge's deck there as high stands in front of the face's end as well
		if (inside(bx + dx, by + dy) && seenLevel((by + dy) * width + bx + dx) >= top)
			return INNER_CORNER;
		final beside = levelIndex[by * width + bx];
		// a higher cell past the end: its face stands in front of this one, which ends against it
		if (beside > top)
			return INNER_CORNER;
		return beside < top ? OUTER_CORNER : 0;
	}

	function noteWedge(bx:Int, by:Int, dx:Int, dy:Int, top:Int, index:Int, end:Int, levels:Int):Void {
		var at = wedgeCount * WEDGE_FIELDS;
		wedges[at++] = bx;
		wedges[at++] = by;
		wedges[at++] = dx;
		wedges[at++] = dy;
		wedges[at++] = top;
		wedges[at++] = index;
		wedges[at++] = end;
		wedges[at] = levels;
		wedgeCount++;
	}

	/**
		The wedges a scan noted, over `span` cells from the cell past a run's end, as a side is: on
		the cells of the chunk that stand lower than the top and that no side covers (another side
		wins), noted in `sides` and `sideRises` as the side's own, drawn into `groups` when given one.
		A wedge of several pieces goes on outward along the run's line, a piece a cell.
	**/
	function drawWedges(c:Chunk, groups:Null<TileGroups>):Void {
		for (w in 0...wedgeCount) {
			final at = w * WEDGE_FIELDS;
			final bx = wedges[at];
			final by = wedges[at + 1];
			final dx = wedges[at + 2];
			final dy = wedges[at + 3];
			final top = wedges[at + 4];
			final index = wedges[at + 5];
			final rise = tileset.rises[index];
			final left = wedges[at + 6] == 0;
			final pieces = left ? riseOuterLefts[index] : riseOuterRights[index];
			// several pieces across: from the cell beside the run outward along its line (the left
			// wedge's in reading order, so its last first), while the ground there stands lower than the top
			final ox = dy != 0 ? (left ? -1 : 1) : 0;
			final oy = dx != 0 ? (left ? -1 : 1) : 0;
			for (j in 0...pieces.length) {
				final baseX = bx + ox * j;
				final baseY = by + oy * j;
				if (j > 0 && (!inside(baseX, baseY) || levelIndex[baseY * width + baseX] >= top))
					break;
				final piece = pieces[left ? pieces.length - 1 - j : j];
				var frames:Null<Array<MapFrame>> = null;
				for (k in 0...rise.span) {
					final sx = baseX + dx * (k + 1);
					final sy = baseY + dy * (k + 1);
					if (!inside(sx, sy))
						break;
					if (sx < c.rect.x0 || sx >= c.rect.x1 || sy < c.rect.y0 || sy >= c.rect.y1)
						continue;
					final i = sy * width + sx;
					if (seenLevel(i) >= top || sides[i] != 0)
						continue;
					if (groups != null && !(hasSideCells && sideCellOver(i))) {
						if (frames == null)
							frames = pieceFramesOf(piece);
						final f = frames[k < frames.length ? k : frames.length - 1];
						groups.add(grid.frameX(sx, sy, f.width), grid.frameY(sx, sy, f.height), f.tile);
					}
					sides[i] = wedges[at + 7];
					sideRises[i] = index;
					sideRole[i] = left ? 4 : 5;
				}
			}
		}
		wedgeCount = 0;
	}

	/** The edge autotile of a cell's terrain: the tileset's for that terrain, else its own; null when it has neither. **/
	function edgeOfCell(cx:Int, cy:Int):Null<String> {
		final t = inside(cx, cy) ? terrainIndex[cy * width + cx] : -1;
		final own = t >= 0 ? tileset.edges.get(tileset.terrains[t].name) : null;
		return own != null ? own : tileset.edge;
	}

	/**
		Where an edge autotile is drawn for a level's mask, within a rectangle of positions: its
		positions (corners of the corner format, cells otherwise) on the level's rim, where the
		terrain on top has this autotile as its edge. The inside of a level is not outlined, so its
		terrains show. Null when nowhere.
	**/
	function rimPositions(mask:Array<Array<Int>>, name:String, format:AutotileFormat, r:CellRect, level = 0):Null<Array<Array<Int>>> {
		final ox = passRect.x0;
		final oy = passRect.y0;
		inline function filled(cx:Int, cy:Int):Bool
			return Autotile.isFilled(mask, cx - ox, cy - oy);
		// a ramp counted as the level above it (`levelMask`): no edge drawn on it, the level open toward it
		final ramps = level > 0 && rampDefs.length > 0;
		inline function rampOn(cx:Int, cy:Int):Bool
			return ramps && inside(cx, cy) && rampIndex[cy * width + cx] >= 0 && levelIndex[cy * width + cx] < level && filled(cx, cy);
		// a bridge's deck counted as the level (`levelMask`): no edge drawn on it, its deck drawn there
		final bridges = level > 0 && bridgeDefs.length > 0;
		inline function bridgeOn(cx:Int, cy:Int):Bool
			return bridges && inside(cx, cy) && bridgeDeck[cy * width + cx] >= level && levelIndex[cy * width + cx] < level;
		final where = gridOver(r);
		var any = false;
		for (cy in r.y0...r.y1) {
			final row = where[cy - oy];
			for (cx in r.x0...r.x1) {
				final rim = switch format {
					case Corner:
						// the cells around the corner, the one below and right of it first: on the
						// rim when some are filled and some not, with the first filled one's edge
						var count = 0;
						var edge:Null<String> = null;
						if (filled(cx, cy)) {
							count++;
							edge = edgeOfCell(cx, cy);
						}
						if (filled(cx - 1, cy)) {
							count++;
							if (edge == null) edge = edgeOfCell(cx - 1, cy);
						}
						if (filled(cx, cy - 1)) {
							count++;
							if (edge == null) edge = edgeOfCell(cx, cy - 1);
						}
						if (filled(cx - 1, cy - 1)) {
							count++;
							if (edge == null) edge = edgeOfCell(cx - 1, cy - 1);
						}
						// a corner whose filled cells are all ramps is round a ramp's foot: no edge;
						// one shared with the level's own cells is drawn, so the edge turns down at
						// the ramp's sides and is open over it, as wide as the ramp
						final rampsAround = ramps ? (rampOn(cx, cy) ? 1 : 0) + (rampOn(cx - 1, cy) ? 1 : 0) + (rampOn(cx, cy - 1) ? 1 : 0)
							+ (rampOn(cx - 1, cy - 1) ? 1 : 0) : 0;
						// likewise round a bridge's deck: the corners it shares with the level are drawn, under the deck
						final bridgesAround = bridges ? (bridgeOn(cx, cy) ? 1 : 0) + (bridgeOn(cx - 1, cy) ? 1 : 0) + (bridgeOn(cx, cy - 1) ? 1 : 0)
							+ (bridgeOn(cx - 1, cy - 1) ? 1 : 0) : 0;
						count > 0 && count < 4 && edge == name && rampsAround + bridgesAround < count;
					case Cross | Blob47 | Hex64 | Connect16:
						var rim = false;
						if (filled(cx, cy) && edgeOfCell(cx, cy) == name && !rampOn(cx, cy) && !bridgeOn(cx, cy)) {
							if (grid.kind == Hex) {
								for (d in 0...6)
									if (!filled(grid.neighbourX(cx, cy, d), grid.neighbourY(cx, cy, d))) rim = true;
							} else
								for (dy in -1...2)
									for (dx in -1...2)
										if (!filled(cx + dx, cy + dy)) rim = true;
						}
						rim;
				};
				if (rim) {
					row[cx - ox] = 1;
					any = true;
				}
			}
		}
		return any ? where : null;
	}

	/** How many levels a cell stands above its neighbour one step away; 0 at the map's edge or when it does not. **/
	function riseToward(cx:Int, cy:Int, dx:Int, dy:Int):Int {
		if (!inside(cx, cy) || !inside(cx + dx, cy + dy))
			return 0;
		// a bridge's deck as high as the cell is no drop: no side falls on it
		final d = levelIndex[cy * width + cx] - seenLevel((cy + dy) * width + cx + dx);
		return d > 0 ? d : 0;
	}

	/** Which of the tileset's rises draws the side of a cell toward a neighbour; -1 when it stands no higher, or the tileset has none for it. **/
	function riseIndexAt(cx:Int, cy:Int, toward:Int, dx:Int, dy:Int):Int {
		#if MULTIANIM_ALLOC_TRACK
		riseLookups++;
		#end
		final levels = riseToward(cx, cy, dx, dy);
		if (levels <= 0)
			return -1;
		return riseOf(cy * width + cx, toward, levels);
	}

	/** Which of the tileset's rises draws a side `levels` high for a cell (by its index) toward a side faced (by its index in `towardNames`): `riseFor`'s answer, worked out once a source (`readRises`). **/
	inline function riseOf(i:Int, toward:Int, levels:Int):Int {
		final key = (toward * (tileset.terrains.length + 1) + terrainIndex[i] + 1) * (platformNames.length + 1) + platformIndex[i] + 1;
		return riseTable[key * riseLevels + (levels < riseLevels ? levels : riseLevels - 1)];
	}

	/**
		How far along its run a cell is, the first one of the run a scan meets (its run goes on
		before it): from the run's start a scan before noted on this line while the rows were as
		they are, else walked back to.
	**/
	function runAlong(slot:Int, b:Int, index:Int, cx:Int, cy:Int, px:Int, py:Int, toward:Int):Int {
		if (runVersion[slot] == rowsVersion && runIndex[slot] == index && runStart[slot] < b && runEnd[slot] >= b - 1)
			return b - runStart[slot];
		final step = towardStep(towardNames[toward]);
		var along = 0;
		while (riseIndexAt(cx - px * (along + 1), cy - py * (along + 1), toward, step.dx, step.dy) == index)
			along++;
		return along;
	}

	/**
		The rise of a tileset for a cell `levels` above its neighbour `toward`: for a cell of a
		platform, that platform's own rises and no other; else the terrain's own in that direction
		when it has any, the ones for every terrain otherwise; among those the one of that many
		levels, else `rise any`. -1 when there is none.
	**/
	public static function riseFor(tileset:TilesetDef, levels:Int, toward:String, terrain:Null<String>, ?platform:Null<String>):Int {
		// a platform's sides are its own: where it has none, nothing is drawn, not the ground's
		var own = false;
		if (terrain != null && platform == null)
			for (r in tileset.rises)
				if (r.toward == toward && r.terrain == terrain && r.platform == null) own = true;
		final wanted = own ? terrain : null;
		final wantedPlatform = platform;
		var any = -1;
		for (i in 0...tileset.rises.length) {
			final r = tileset.rises[i];
			if (r.toward != toward || r.terrain != wanted || r.platform != wantedPlatform)
				continue;
			if (r.rise == levels)
				return i;
			if (r.rise == 0)
				any = i;
		}
		return any;
	}

	/**
		The piece of a side a cell takes: its ends (`left` the run's first, left or top, or its first
		cells for several pieces; `right` its last, or its last cells; `endOf`; `innerLeft`/`innerRight` in their place where that end stops against higher ground,
		`innerFirst`/`innerLast`), or a side one cell wide (`singleInnerLeft`/`singleInnerRight`/
		`singleInner` where one end or both stop so), where the rise names them; else its middle,
		the one whose turn it is `along` the run when the rise has several.
	**/
	/** A rise's pieces as `collide { }` names them, by the role a side's cell has (`sideRole`). **/
	static final RISE_PIECES = [
		"side", "left", "right", "single", "outerLeft", "outerRight", "innerLeft", "innerRight", "singleInnerLeft", "singleInnerRight", "singleInner"
	];

	/** Which of `RISE_PIECES` `sidePiece` draws on a cell (a middle of several taken in turn is `side`). **/
	static function sideRoleOf(rise:TilesetRiseDef, lefts:Int, rights:Int, before:Bool, after:Bool, along:Int, ahead:Int, innerFirst:Bool, innerLast:Bool):Int {
		if (!before && !after) {
			if (innerFirst && innerLast && rise.singleInner != null)
				return 10;
			if (innerFirst && !innerLast && rise.singleInnerLeft != null)
				return 8;
			if (innerLast && !innerFirst && rise.singleInnerRight != null)
				return 9;
			if (rise.single != null)
				return 3;
			if (innerFirst && rise.innerLeft != null)
				return 6;
			if (innerLast && rise.innerRight != null)
				return 7;
			return 0;
		}
		return switch endOf(rise, lefts, rights, along, ahead, innerFirst, innerLast) {
			case END_INNER_LEFT: 6;
			case END_LEFT: 1;
			case END_INNER_RIGHT: 7;
			case END_RIGHT: 2;
			default: 0;
		};
	}

	static inline final END_NONE = 0;
	static inline final END_LEFT = 1;
	static inline final END_INNER_LEFT = 2;
	static inline final END_RIGHT = 3;
	static inline final END_INNER_RIGHT = 4;

	/**
		Which end of a run of two cells or more a cell is in, `along` cells from its first and `ahead`
		from its last: the left end's first `lefts` cells (its first alone, `innerLeft`, where the run
		starts against higher ground and the rise has that piece), the right end's last `rights` (so
		at its end); a cell both could take the nearer end's, the left on a tie; else none, a middle.
	**/
	static function endOf(rise:TilesetRiseDef, lefts:Int, rights:Int, along:Int, ahead:Int, innerFirst:Bool, innerLast:Bool):Int {
		final innerLeft = innerFirst && rise.innerLeft != null;
		final innerRight = innerLast && rise.innerRight != null;
		final leftZone = innerLeft ? 1 : lefts;
		final rightZone = innerRight ? 1 : rights;
		if (along < leftZone && (along <= ahead || ahead >= rightZone))
			return innerLeft ? END_INNER_LEFT : END_LEFT;
		if (ahead < rightZone)
			return innerRight ? END_INNER_RIGHT : END_RIGHT;
		return END_NONE;
	}

	function sidePiece(rise:TilesetRiseDef, lefts:Array<String>, rights:Array<String>, before:Bool, after:Bool, along:Int, ahead:Int, innerFirst = false,
			innerLast = false):String {
		if (!before && !after) {
			final innerLeft:Null<String> = innerFirst ? rise.innerLeft : null;
			final innerRight:Null<String> = innerLast ? rise.innerRight : null;
			final inner:Null<String> = innerFirst && innerLast ? rise.singleInner : innerFirst ? rise.singleInnerLeft : innerLast ? rise.singleInnerRight : null;
			final piece:Null<String> = inner ?? rise.single ?? innerLeft ?? innerRight;
			if (piece != null)
				return piece;
		} else {
			// a cell with the run before it is past its first, whether or not it was numbered (`along` 0 off the square grid)
			final at = before && along == 0 ? 1 : along;
			final piece:Null<String> = switch endOf(rise, lefts.length, rights.length, at, ahead, innerFirst, innerLast) {
				case END_INNER_LEFT: rise.innerLeft;
				case END_LEFT: lefts[at];
				case END_INNER_RIGHT: rise.innerRight;
				case END_RIGHT: rights[rights.length - 1 - ahead];
				default: null;
			};
			if (piece != null)
				return piece;
		}
		// the run's first cells are its left end, so the first middle is the cell after them
		final turn = along >= lefts.length ? along - lefts.length : along;
		return rise.sides[turn % rise.sides.length];
	}

	function cellDef(name:String):Null<TilesetCellDef> {
		for (c in tileset.cells)
			if (c.name == name) return c;
		return null;
	}

	/** Whether a layer's entry stands among the actors on one cell (not an object of several cells). **/
	static function standsAlone(entry:LayerEntry):Bool {
		final cell = entry.cell;
		return entry.draw == "actors"
			&& (cell == null || ((cell.width == null || cell.width == 1) && (cell.height == null || cell.height == 1)));
	}

	/** Whether a frame drawn from `y` on cell (cx, cy) reaches below the cell's own top somewhere (`TileGrid.bottomAt`). **/
	function reachesBelow(cx:Int, cy:Int, y:Float, tile:h2d.Tile):Bool {
		return y + tile.dy + tile.height > grid.bottomAt(cx, cy, grid.pixelX(cx, cy));
	}

	/**
		What of the frames standing on a cell (a layer's `draw: actors` cell of one cell) reaches below
		the cell's own top, drawn with the ground in the cell's place: a building drawn on its block
		has the block's sides there, which the cells in front cover as they cover a terrain's. The
		rest of the frame stands among the actors (`drawLayers`).
	**/
	function emitStandingBelow(cx:Int, cy:Int, sink:TileSink):Void {
		for (li in 0...layerCell.length) {
			final e = layerCell[li][cy * width + cx];
			if (e < 0)
				continue;
			final entry = layerEntries[li][e];
			if (!standsAlone(entry))
				continue;
			final frames = entry.frames;
			final clock = entry.clock;
			final count = clock >= 0 ? frames.length : 1;
			for (k in 0...count) {
				final frame = clock >= 0 ? frames[k] : frames[Autotile.variantAt(cx, cy, frames.length)];
				final y = grid.frameY(cx, cy, frame.height) - liftAt(cx, cy) + entry.offsetY;
				if (reachesBelow(cx, cy, y, frame.tile))
					addCut(clock >= 0 ? new FrameSink(sink, clock, count, k) : sink, cx, cy, grid.frameX(cx, cy, frame.width) + entry.offsetX, y, frame.tile, false);
			}
		}
	}

	/**
		A frame standing on cell (cx, cy), drawn from (x, y), cut along the cell's lower outline
		(`TileGrid.bottomAt`) in columns `CUT` pixels wide: the part above the outline (`above`), or
		the part below it. What is beside the cell's box is all above.
	**/
	function addCut(sink:TileSink, cx:Int, cy:Int, x:Float, y:Float, tile:h2d.Tile, above:Bool):Void {
		final left = x + tile.dx;
		final top = y + tile.dy;
		final w = Std.int(tile.width);
		final h = Std.int(tile.height);
		final boxLeft = grid.pixelX(cx, cy);
		final boxRight = boxLeft + grid.tileWidth;
		var sx = 0;
		while (sx < w) {
			final cw = sx + CUT > w ? w - sx : CUT;
			final mid = left + sx + cw / 2;
			var r = h;
			if (mid > boxLeft && mid < boxRight) {
				r = Math.floor(grid.bottomAt(cx, cy, mid) - top);
				if (r < 0) r = 0;
				if (r > h) r = h;
			}
			if (above) {
				if (r > 0)
					sink.add(left + sx, top, tile.sub(sx, 0, cw, r));
			} else if (r < h)
				sink.add(left + sx, top + r, tile.sub(sx, r, cw, h - r));
			sx += cw;
		}
	}

	function drawLayers(c:Chunk):Void {
		// a lifted map draws a raised cell's side on the cell, a piece a level: a cell drawn in the
		// side's place goes with those pieces (`emitSideCells`), and as an `under` cell where none is
		final liftsSides = lift > 0 && def.levels.length > 0;
		for (li in 0...def.layers.length) {
			final entries = layerEntries[li];
			final at = layerCell[li];
			final under = new TileGroups(this, c, underPass + li);
			final over = new TileGroups(this, c, overPass + li);
			final top = new TileGroups(this, c, topPass + li);
			// in the sides' pass, after the sides: in place of the pieces it covers, which `scanRises` left out
			final side:Null<TileGroups> = hasSideCells ? new TileGroups(this, c, sidePass) : null;
			for (cy in c.rect.y0...c.rect.y1)
				for (cx in c.rect.x0...c.rect.x1) {
					final e = at[cy * width + cx];
					if (e < 0)
						continue;
					final entry = entries[e];
					var draw = entry.draw;
					if (draw == "side" && liftsSides) {
						if (liftedDrop(cx, cy) > 0)
							continue;
						draw = "under";
					}
					final frames = entry.frames;
					// a cell that plays its frames (`fps:`) draws each in turn, into a run its clock
					// shows; one that does not draws the variant its position picks
					final clock = entry.clock;
					final count = clock >= 0 ? frames.length : 1;
					final objectsBefore = c.objects.length;
					final framesFrom:Array<Int> = clock >= 0 ? [] : EMPTY_ROW;
					for (k in 0...count) {
						if (clock >= 0)
							framesFrom.push(c.objects.length);
						final autotiled = entry.autotile != null ? autotileCellPiece(at, entries, entry, cx, cy) : null;
						if (entry.autotile != null && autotiled == null)
							continue;
						final frame = autotiled != null ? autotiled : clock >= 0 ? frames[k] : frames[Autotile.variantAt(cx, cy, frames.length)];
						final tile = frame.tile;
						// a quarter turn is drawn turned about the frame's corner, moved back onto its square: the
						// legend's, or the one an autotile's mapping gives its piece (a cell drawn by an autotile
						// has no legend turn)
						final turns = autotiled != null ? pieceTurns : entry.turns;
						final angle = turns * Math.PI / 2;
						inline function put(sink:TileSink, x:Float, y:Float, tile:h2d.Tile)
							if (turns == 0) {
								if (clock >= 0) sink.addFrame(clock, count, k, x, y, tile) else sink.add(x, y, tile);
							} else if (clock >= 0)
								sink.addFrameTurned(clock, count, k, turns == 1 ? x + frame.width : x, turns == 3 ? y + frame.width : y, tile, angle);
							else
								sink.addTurned(turns == 1 ? x + frame.width : x, turns == 3 ? y + frame.width : y, tile, angle);
						// an object of several cells is drawn from its top-left, the layer's character at its
						// anchor; off the square grid it stands on its footprint's box
						var x:Float, y:Float;
						var footY = 0.0;
						var footprint:Null<CellRect> = null;
						if (grid.kind == Orthogonal) {
							// the tileset's offset moves the picture; what stands among the actors still
							// sorts by its cells (below)
							x = (cx - entry.anchorX) * tileSize + grid.offsetX + entry.offsetX;
							y = (cy - entry.anchorY) * tileSize + grid.offsetY + entry.offsetY;
						} else {
							final r = footprintOf(entry.cell, cx, cy);
							footprint = r;
							final box = grid.bounds(r.x0, r.y0, r.x1, r.y1, scratchBounds);
							x = grid.frameLeft(box.xMin, frame.width, box.width) + entry.offsetX;
							// on a raised cell, lifted with it (an object by its anchor's level)
							y = grid.frameTop(box.yMin, frame.height, box.height) - liftAt(cx, cy) + entry.offsetY;
							footY = (box.yMin + box.yMax) / 2;
						}
						// a raised cell's own cells under the actors are drawn on its column, among them
						final column = draw != "actors" && draw != "over" && draw != "top" ? columnOf.get(cy * width + cx) : null;
						if (column != null) {
							put(column, x, y, tile);
							continue;
						}
						switch draw {
							case "actors":
								// an object of several cells off the square grid: in strips, each sorted by
								// the front cell of the footprint under it
								if (footprint != null && (footprint.x1 - footprint.x0 > 1 || footprint.y1 - footprint.y0 > 1)) {
									if (grid.kind == Isometric)
										addStrips(c, footprint, x, y, tile);
									else
										addHexStrips(c, footprint, x, y, tile);
									continue;
								}
								// off the square grid, what reaches below the cell's top is the ground's, drawn
								// with it (`emitStandingBelow`); the rest stands among the actors, sorted by
								// the middle of the cell's box
								if (grid.kind != Orthogonal && chunkPlans.length > 0 && reachesBelow(cx, cy, y, tile)) {
									final standing = new ColumnTiles(this, c, footY);
									standing.object.visible = c.shown;
									actors.add(standing.object, 0);
									c.objects.push(standing.object);
									addCut(standing, cx, cy, x, y, tile, true);
									continue;
								}
								// turned a quarter (the square grid only): a group of its one tile, turned, its y its feet
								if (turns != 0) {
									final cells = entry.cell != null && entry.cell.height != null ? entry.cell.height : 1;
									final picture = y - entry.offsetY + frame.height;
									final standsOn = (cy - entry.anchorY + cells) * tileSize;
									final feet = picture > standsOn ? picture : standsOn;
									final g = new h2d.TileGroup(tile);
									g.y = feet;
									g.addTransform(turns == 1 ? x + frame.width : x, (turns == 3 ? y + frame.width : y) - feet, 1, 1, angle, tile);
									g.visible = c.shown;
									actors.add(g, 0);
									c.objects.push(g);
									continue;
								}
								// among the actors, standing on its feet: its y is its bottom edge, which sorts
								// it; off the square grid, the middle of its footprint's box
								final t = tile.clone();
								final sprite = new h2d.Bitmap(t);
								sprite.x = x;
								if (grid.kind == Orthogonal) {
									// its feet the bottom of its picture as drawn, the tileset's offset in it, or
									// of the cells it stands on, whichever is lower on screen: a frame lifted by
									// the offset still stands on its row, one shorter than its cells on their
									// bottom. The cell's own offset moves the picture, not where it sorts: a
									// decal drawn lower on a wall's face still sorts with the wall. Where it is
									// drawn does not change.
									final cells = entry.cell != null && entry.cell.height != null ? entry.cell.height : 1;
									final picture = y - entry.offsetY + frame.height;
									final standsOn = (cy - entry.anchorY + cells) * tileSize;
									final feet = picture > standsOn ? picture : standsOn;
									t.dy += y - feet;
									sprite.y = feet;
								} else {
									t.dy += y - footY;
									sprite.y = footY;
								}
								sprite.visible = c.shown;
								actors.add(sprite, 0);
								c.objects.push(sprite);
							case "over": put(over, x, y, tile);
							case "top": put(top, x, y, tile);
							case "side" if (side != null): put(side, x, y, tile);
							default: put(under, x, y, tile);
						}
					}
					if (clock >= 0 && c.objects.length > objectsBefore)
						animateObjects(c, entry, clock, framesFrom);
				}
			final corners = cornerCell[li];
			if (corners != null)
				drawCorners(c, entries, corners, under, over, top);
		}
	}

	/**
		A post of a layer on corners on the isometric grid: its piece centred across corner (x, y), the
		top of cell (x, y)'s diamond, standing half a cell below it, on the highest of the four cells
		about the corner (lifted with it). `over` and `top` as their passes; otherwise among the actors,
		sorted right after the frontmost of those highest cells' columns (`columnSortY`), so it is
		drawn on their tops and behind every cell in front of it, whatever their height.
	**/
	function drawIsoCorner(c:Chunk, entry:LayerEntry, f:MapFrame, x:Int, y:Int, over:TileGroups, top:TileGroups):Void {
		var highest = 0;
		for (dy in -1...1)
			for (dx in -1...1) {
				final l = lift > 0 && inside(x + dx, y + dy) ? levelIndex[(y + dy) * width + x + dx] : 0;
				if (l > highest) highest = l;
			}
		var sortY = Math.NEGATIVE_INFINITY;
		for (dy in -1...1)
			for (dx in -1...1) {
				final l = lift > 0 && inside(x + dx, y + dy) ? levelIndex[(y + dy) * width + x + dx] : 0;
				if (l == highest) {
					final s = columnSortY(x + dx, y + dy);
					if (s > sortY) sortY = s;
				}
			}
		final px = grid.cornerX(x, y) + Std.int((grid.tileWidth - f.width) / 2) + grid.offsetX + entry.offsetX;
		final py = grid.cornerY(x, y) + grid.tileHeight - f.height - highest * lift + grid.offsetY + entry.offsetY;
		switch entry.draw {
			case "over": over.add(px, py, f.tile);
			case "top": top.add(px, py, f.tile);
			default:
				final feet = sortY + 0.25;
				final t = f.tile.clone();
				t.dy += py - feet;
				final sprite = new h2d.Bitmap(t);
				sprite.x = px;
				sprite.y = feet;
				sprite.visible = c.shown;
				actors.add(sprite, 0);
				c.objects.push(sprite);
		}
	}

	/** Every piece a cell drawn by an autotile (`autotile:`) may draw: how far it reaches past its cell. **/
	function autotilePieces(name:String):Array<MapFrame> {
		final tileAt = tiles.autotileTile;
		if (tileAt == null)
			throw BuilderError.of('tilemap $mapName: its tiles give no autotile tile by index, which a cell drawn by an autotile needs', "tilemap_cell_autotile");
		final pieces:Array<MapFrame> = [];
		for (index in 0...Autotile.CONNECT16_TILE_COUNT) {
			final f = tileAt(name, index, 0, 0);
			if (f != null)
				pieces.push(f);
		}
		return pieces;
	}

	/**
		The piece a layer cell drawn by an autotile draws at (cx, cy): joined to the same cell on each
		side that has it, N 1, E 2, S 4, W 8; null for none. The quarter turn its mapping gives it in
		`pieceTurns` (0 for none), until the next piece is looked up.
	**/
	function autotileCellPiece(at:Array<Int>, entries:Array<LayerEntry>, entry:LayerEntry, cx:Int, cy:Int):Null<MapFrame> {
		final name = entry.name;
		inline function same(x:Int, y:Int):Bool {
			final e = x < 0 || y < 0 || x >= width || y >= height ? -1 : at[y * width + x];
			return e >= 0 && entries[e].name == name;
		}
		final index = (same(cx, cy - 1) ? 1 : 0) | (same(cx + 1, cy) ? 2 : 0) | (same(cx, cy + 1) ? 4 : 0) | (same(cx - 1, cy) ? 8 : 0);
		return autotilePiece(entry.autotile ?? "", index, cx, cy);
	}

	// The quarter turn (0, 1 or 3) of the piece `autotilePiece` last gave
	var pieceTurns = 0;

	/** An autotile's piece for an index at (x, y) (`TileMapTiles.autotileTile`), its quarter turn in `pieceTurns`; null for none. **/
	function autotilePiece(name:String, index:Int, x:Int, y:Int):Null<MapFrame> {
		final tileAt = tiles.autotileTile;
		final f = tileAt == null ? null : tileAt(name, index, x, y);
		final turnAt = tiles.autotileTurn;
		pieceTurns = f == null || turnAt == null ? 0 : turnAt(name, index, x, y);
		return f;
	}

	/**
		A layer on corners in a chunk: every corner the chunk owns (its cells' top-left ones, and along
		the map's right and bottom edges the last ones too) with a cell on it, its autotile's piece picked
		by the same cell on the four corners beside it (N 1, E 2, S 4, W 8: a fence's posts joined along
		the cells' edges), centred on the corner across and standing half a cell below it, so a frame
		taller than a cell reaches up. `draw: sorted` (`actors`) puts it among the actors sorted by the
		corner's line: after whoever stands in the row above it, before whoever stands in the row below.
	**/
	function drawCorners(c:Chunk, entries:Array<LayerEntry>, corners:Array<Int>, under:TileGroups, over:TileGroups, top:TileGroups):Void {
		// on the isometric grid as on the square one: a corner is cell (x, y)'s top, its neighbours along
		// the diamonds' edges
		final tileAt = tiles.autotileTile;
		if (tileAt == null)
			return;
		final stride = width + 1;
		final x1 = c.rect.x1 == width ? width + 1 : c.rect.x1;
		final y1 = c.rect.y1 == height ? height + 1 : c.rect.y1;
		final half = Std.int(tileSize / 2);
		for (y in c.rect.y0...y1)
			for (x in c.rect.x0...x1) {
				final e = corners[y * stride + x];
				if (e < 0)
					continue;
				final entry = entries[e];
				final name = entry.name;
				inline function same(nx:Int, ny:Int):Bool {
					final n = nx < 0 || ny < 0 || nx > width || ny > height ? -1 : corners[ny * stride + nx];
					return n >= 0 && entries[n].name == name;
				}
				final index = (same(x, y - 1) ? 1 : 0) | (same(x + 1, y) ? 2 : 0) | (same(x, y + 1) ? 4 : 0) | (same(x - 1, y) ? 8 : 0);
				final f = autotilePiece(entry.autotile ?? "", index, x, y);
				if (f == null)
					continue;
				if (grid.kind != Orthogonal) {
					drawIsoCorner(c, entry, f, x, y, over, top);
					continue;
				}
				final px = x * tileSize - Std.int(f.width / 2) + grid.offsetX + entry.offsetX;
				final py = y * tileSize + half - f.height + grid.offsetY + entry.offsetY;
				// a piece its mapping turns a quarter (its frame square): turned about the frame's corner,
				// moved back onto its box
				final turns = pieceTurns;
				final angle = turns * Math.PI / 2;
				final tx = turns == 1 ? px + f.width : px;
				final ty = turns == 3 ? py + f.width : py;
				switch entry.draw {
					case "actors":
						final feet = y * tileSize + grid.offsetY;
						if (turns != 0) {
							// a group of its one tile, turned, its y its feet
							final g = new h2d.TileGroup(f.tile);
							g.y = feet;
							g.addTransform(tx, ty - feet, 1, 1, angle, f.tile);
							g.visible = c.shown;
							actors.add(g, 0);
							c.objects.push(g);
							continue;
						}
						final t = f.tile.clone();
						t.dy += py - feet;
						final sprite = new h2d.Bitmap(t);
						sprite.x = px;
						sprite.y = feet;
						sprite.visible = c.shown;
						actors.add(sprite, 0);
						c.objects.push(sprite);
					case "over": if (turns != 0) over.addTurned(tx, ty, f.tile, angle) else over.add(px, py, f.tile);
					case "top": if (turns != 0) top.addTurned(tx, ty, f.tile, angle) else top.add(px, py, f.tile);
					default: if (turns != 0) under.addTurned(tx, ty, f.tile, angle) else under.add(px, py, f.tile);
				}
			}
	}

	/**
		The objects among the actors a cell that plays its frames drew, frame by frame from
		`framesFrom[k]` in the chunk's objects: each piece (a sprite, a standing part, a strip) of every
		frame in one holder among the actors, sorted where the first frame's piece is, the frames in it
		shown in turn by the cell's clock. The holder goes with its chunk; the frames inside it, with the
		clock. Frames that cut into a different number of pieces are a `tilemap_cell_fps` error.
	**/
	function animateObjects(c:Chunk, entry:LayerEntry, clock:Int, framesFrom:Array<Int>):Void {
		final count = framesFrom.length;
		final drawn = c.objects.splice(framesFrom[0], c.objects.length - framesFrom[0]);
		final pieces = (count > 1 ? framesFrom[1] : drawn.length + framesFrom[0]) - framesFrom[0];
		// every frame as many pieces as the first, not only the sum: 2, 1 and 3 add up as three 2s do
		var alike = pieces * count == drawn.length;
		for (k in 1...count - 1)
			if (framesFrom[k + 1] - framesFrom[k] != pieces)
				alike = false;
		if (!alike)
			throw BuilderError.of('tilemap $mapName: cell ' + entry.name + ' plays its frames (fps:), but they are not alike: they cut into different pieces among the actors',
				"tilemap_cell_fps");
		for (j in 0...pieces) {
			final first = drawn[j];
			final holder = new h2d.Object();
			holder.y = first.y;
			final shown:Array<h2d.Object> = [];
			for (k in 0...count) {
				final o = drawn[k * pieces + j];
				o.remove();
				o.y -= holder.y;
				o.visible = true;
				holder.addChild(o);
				shown.push(o);
			}
			holder.visible = c.shown;
			actors.add(holder, 0);
			c.objects.push(holder);
			animate(c, clock, shown);
		}
	}

	/**
		An object of several cells on the isometric grid, among the actors in strips half a cell wide:
		each sorted by the front cell of the footprint under it (the one lowest on screen), less a
		quarter of a pixel (after the raised cells it stands on, before an actor on that cell). One key
		for the whole object, its footprint's middle, is wrong beside a long side: an actor in front of
		the side's far end is behind the middle. The cuts are the cells' half columns, moved by
		`tileOffset` as the frame is; what the frame draws past the footprint goes with the end strip.
	**/
	function addStrips(c:Chunk, r:CellRect, x:Float, y:Float, tile:h2d.Tile):Void {
		final half = grid.columnStep;
		// the footprint's half columns on screen: cell (cx, cy) covers cx - cy - 1 and cx - cy
		final k0 = r.x0 - r.y1;
		final k1 = r.x1 - r.y0 - 1;
		final left = x + tile.dx;
		final right = left + tile.width;
		for (k in k0...k1 + 1) {
			var a = k == k0 ? left : k * half + grid.offsetX;
			var b = k == k1 ? right : (k + 1) * half + grid.offsetX;
			if (a < left) a = left;
			if (b > right) b = right;
			if (b <= a)
				continue;
			// of the footprint's cells with cx - cy = k or k + 1, the lowest on screen (the most cx + cy)
			var best = -0x7FFFFFFF;
			var frontX = 0, frontY = 0;
			for (d in k...k + 2) {
				final fy = r.y1 - 1 < r.x1 - 1 - d ? r.y1 - 1 : r.x1 - 1 - d;
				final fx = fy + d;
				if (fx < r.x0 || fy < r.y0 || fx + fy <= best)
					continue;
				best = fx + fy;
				frontX = fx;
				frontY = fy;
			}
			addStrip(c, x, y, tile, left, a, b, grid.pixelY(frontX, frontY) + grid.tileHeight / 2 - 0.25);
		}
	}

	/**
		An object of several cells on the hex grid, among the actors in strips, as `addStrips` does on
		the isometric grid: the footprint's cells' boxes cut the screen at their left and right edges
		(half a cell apart on pointy hexes; a slant's width and a side's in turn on flat ones), each
		piece sorted by the front cell over it (the lowest on screen of the footprint's cells whose box
		covers it) less a quarter of a pixel. Pieces side by side with the same front row are one strip:
		a pointy footprint's front row is one, its pushed rows' jagged ends their own. One key for the
		whole object, its footprint's middle, puts an actor beside a back row in front of the front
		row's corner over it.
	**/
	function addHexStrips(c:Chunk, r:CellRect, x:Float, y:Float, tile:h2d.Tile):Void {
		final w = grid.tileWidth;
		final cuts:Array<Float> = [];
		for (cy in r.y0...r.y1)
			for (cx in r.x0...r.x1) {
				final px = grid.pixelX(cx, cy) + grid.offsetX;
				if (cuts.indexOf(px) < 0)
					cuts.push(px);
				if (cuts.indexOf(px + w) < 0)
					cuts.push(px + w);
			}
		cuts.sort((p, q) -> p < q ? -1 : (p > q ? 1 : 0));
		final left = x + tile.dx;
		final right = left + tile.width;
		final last = cuts.length - 2;
		var start = left;
		var key = Math.NaN;
		for (i in 0...last + 1) {
			// the front cell over the piece: the most pixelY among the cells whose box covers its middle
			final mid = (cuts[i] + cuts[i + 1]) / 2;
			var front = Math.NEGATIVE_INFINITY;
			for (cy in r.y0...r.y1)
				for (cx in r.x0...r.x1) {
					final px = grid.pixelX(cx, cy) + grid.offsetX;
					final py = grid.pixelY(cx, cy);
					if (px <= mid && mid < px + w && py > front)
						front = py;
				}
			final k = front + grid.tileHeight / 2 - 0.25;
			if (i > 0 && k != key) {
				addStrip(c, x, y, tile, left, start, cuts[i], key);
				start = cuts[i];
			}
			key = k;
		}
		addStrip(c, x, y, tile, left, start, right, key);
	}

	/** One strip of an object among the actors: its frame's columns from `a` to `b` (map pixels, kept within the frame), sorted at `sortY`. **/
	function addStrip(c:Chunk, x:Float, y:Float, tile:h2d.Tile, left:Float, a:Float, b:Float, sortY:Float):Void {
		final right = left + tile.width;
		if (a < left)
			a = left;
		if (b > right)
			b = right;
		if (b <= a)
			return;
		final sprite = new h2d.Bitmap(tile.sub(a - left, 0, b - a, tile.height, tile.dx + a - left, tile.dy + y - sortY));
		sprite.x = x;
		sprite.y = sortY;
		sprite.visible = c.shown;
		actors.add(sprite, 0);
		c.objects.push(sprite);
	}

	/**
		A chunk's cells' metadata, merged once a draw: the terrain's, a side's over it, then each
		layer's cell there (an object's on every cell it covers). A cell with its terrain's alone
		shares the terrain's settings; any other combination of sources is merged once and shared
		by every cell of it.
	**/
	function mergeMetadata(c:Chunk):Void {
		final layers = def.layers.length;
		for (cy in c.rect.y0...c.rect.y1)
			for (cx in c.rect.x0...c.rect.x1) {
				final i = cy * width + cx;
				final t = terrainIndex[i];
				final o = overlayCombo[i];
				final r = sideRises[i];
				var more = o > 0 || (r >= 0 && riseMetadata[r] != null);
				for (li in 0...layers) {
					final anchor = covers[li][i];
					if (anchor >= 0 && entryAt(li, anchor).metadata != null)
						more = true;
				}
				if (!more) {
					metadata[i] = t >= 0 ? terrainSettings[t] : NO_METADATA;
					continue;
				}
				if (intMetadataKeys) {
					var key = ((t + 1) * overlayComboBits.length + o) * (riseMetadata.length + 1) + r + 1;
					for (li in 0...layers) {
						final anchor = covers[li][i];
						key = key * (layerEntries[li].length + 1) + (anchor >= 0 ? layerCell[li][anchor] + 1 : 0);
					}
					var settings = mergedByKey.get(key);
					if (settings == null) {
						settings = mergedOf(t, o, r, i);
						mergedByKey.set(key, settings);
					}
					metadata[i] = settings;
					continue;
				}
				var key = '$t|$o|$r';
				for (li in 0...layers) {
					final anchor = covers[li][i];
					key += '|' + (anchor >= 0 ? layerCell[li][anchor] : -1);
				}
				#if MULTIANIM_ALLOC_TRACK
				metadataKeyStrings++;
				#end
				var settings = mergedSettings.get(key);
				if (settings == null) {
					settings = mergedOf(t, o, r, i);
					mergedSettings.set(key, settings);
				}
				metadata[i] = settings;
			}
	}

	/** A cell's metadata sources merged: its terrain's, its overlays' (set `o`) in the tileset's order, the rise's of a side over it, then each layer's cell there, a later one winning. **/
	function mergedOf(t:Int, o:Int, r:Int, i:Int):BuilderResolvedSettings {
		final merged = new Map<String, SettingValue>();
		if (t >= 0)
			takeMetadata(merged, terrainMetadata[t]);
		final bits = overlayComboBits[o];
		if (bits != 0)
			for (k in 0...overlayBitOf.length)
				if ((overlayBitOf[k] & bits) != 0)
					takeMetadata(merged, terrainMetadata[k]);
		if (r >= 0)
			takeMetadata(merged, riseMetadata[r]);
		for (li in 0...def.layers.length) {
			final anchor = covers[li][i];
			if (anchor >= 0)
				takeMetadata(merged, entryAt(li, anchor).metadata);
		}
		return new BuilderResolvedSettings(merged);
	}

	static function takeMetadata(into:Map<String, SettingValue>, from:ResolvedSettings):Void {
		if (from == null)
			return;
		for (k => v in from)
			into.set(k, v);
	}

	/** The frames of a rise's side piece, looked up as it is first drawn and kept until the source changes. **/
	function pieceFramesOf(name:String):Array<MapFrame> {
		var frames = pieceFrames.get(name);
		if (frames == null) {
			frames = framesOf(tileset.atlas, name);
			pieceFrames.set(name, frames);
		}
		return frames;
	}

	/**
		The frames of a layer's cell with no sheet of its own: in the sheet of the tileset that has the
		cell, or (a map of several tilesets) the first of their sheets that has its name.
	**/
	function tilesetCellFrames(cell:Null<TilesetCellDef>, name:String):Array<MapFrame> {
		final own = cell != null ? cell.atlas : null;
		if (own != null)
			return framesOf(own, name);
		final atlases = tileset.atlases;
		if (atlases != null)
			for (a in atlases) {
				final frames = tiles.frames(a, name);
				if (frames != null && frames.length > 0)
					return frames;
			}
		return framesOf(tileset.atlas, name);
	}

	/** The frames of a name, which the builder checked were there; `layersOwn` for a layer's own sheet. **/
	function framesOf(sheet:String, name:String, layersOwn = false):Array<MapFrame> {
		final frames = layersOwn && tiles.layerFrames != null ? tiles.layerFrames(sheet, name) : tiles.frames(sheet, name);
		if (frames == null || frames.length == 0)
			throw BuilderError.of('tilemap $mapName: sheet $sheet has no cell $name', "tilemap_missing_cell");
		return frames;
	}

	/**
		An atlas frame as a map draws it: its tile placed in its untrimmed frame (`offset:` from the
		frame's left and bottom, as libGDX writes it), and that frame's size (`orig:`). A frame with no
		`orig:` is its tile, whole.
	**/
	public static function frameOf(f:bh.stateanim.AnimationFrame):MapFrame {
		if (f.width <= 0 || f.height <= 0)
			return tileFrame(f.tile);
		return {tile: f.placedAbout(0, 0).tile, width: f.width, height: f.height};
	}

	/** A tile drawn whole: its frame is its own size. **/
	public static function tileFrame(t:h2d.Tile):MapFrame {
		return {tile: t, width: Std.int(t.width), height: Std.int(t.height)};
	}

	static function replaceAt(row:String, i:Int, char:String):String {
		return row.substr(0, i) + char + row.substr(i + 1);
	}

	static function mapToObject<T>(m:Map<String, T>):Dynamic {
		final o = {};
		for (k => v in m)
			Reflect.setField(o, k, v);
		return o;
	}

	/** The rows are the map's own: changing a cell must not change the file's parse, shared by every map built from it. **/
	static function copyOf(def:TilemapDef):TilemapDef {
		return {
			tileset: def.tileset,
			tilesetImport: def.tilesetImport,
			moreTilesets: def.moreTilesets,
			width: def.width,
			height: def.height,
			legend: def.legend,
			terrain: def.terrain.copy(),
			levels: def.levels.copy(),
			levelLegend: def.levelLegend,
			levelPlatforms: def.levelPlatforms,
			levelRamps: def.levelRamps,
			levelCuts: def.levelCuts,
			levelBridges: def.levelBridges,
			layers: [
				for (l in def.layers)
					({name: l.name, legend: l.legend, rows: l.rows.copy(), sheet: l.sheet, draw: l.draw, on: l.on, rules: l.rules, seed: l.seed, turns: l.turns, offsetX: l.offsetX, offsetY: l.offsetY,
						parallaxX: l.parallaxX, parallaxY: l.parallaxY} : TilemapLayerDef)
			],
			marks: def.marks,
			line: def.line,
		};
	}
}

/** Where tiles are put as a chunk is drawn: a chunk's part of a pass, or a raised cell's column. **/
private interface TileSink {
	/** A still tile. **/
	function add(x:Float, y:Float, tile:h2d.Tile):Void;

	/** Frame `frame` of `frames` of an animated terrain's tile (`terrain` its index): shown as its terrain's clock says. **/
	function addFrame(terrain:Int, frames:Int, frame:Int, x:Float, y:Float, tile:h2d.Tile):Void;

	/** A still tile turned `angle` (radians, clockwise) about (x, y), its own origin there. **/
	function addTurned(x:Float, y:Float, tile:h2d.Tile, angle:Float):Void;

	/** `addFrame`'s tile, turned as `addTurned`'s. **/
	function addFrameTurned(terrain:Int, frames:Int, frame:Int, x:Float, y:Float, tile:h2d.Tile, angle:Float):Void;
}

/** A sink's frame `frame` of `frames` of a clock: what is added to it is that frame's (a cell that plays its frames, cut as a still one is). **/
private class FrameSink implements TileSink {
	final inner:TileSink;
	final clock:Int;
	final frames:Int;
	final frame:Int;

	public function new(inner:TileSink, clock:Int, frames:Int, frame:Int) {
		this.inner = inner;
		this.clock = clock;
		this.frames = frames;
		this.frame = frame;
	}

	public function add(x:Float, y:Float, tile:h2d.Tile):Void {
		inner.addFrame(clock, frames, frame, x, y, tile);
	}

	public function addFrame(clock:Int, frames:Int, frame:Int, x:Float, y:Float, tile:h2d.Tile):Void {
		inner.addFrame(clock, frames, frame, x, y, tile);
	}

	public function addTurned(x:Float, y:Float, tile:h2d.Tile, angle:Float):Void {
		inner.addFrameTurned(clock, frames, frame, x, y, tile, angle);
	}

	public function addFrameTurned(clock:Int, frames:Int, frame:Int, x:Float, y:Float, tile:h2d.Tile, angle:Float):Void {
		inner.addFrameTurned(clock, frames, frame, x, y, tile, angle);
	}
}

/**
	Tiles kept in the order they are added, under one parent made as the first is: still tiles in a
	TileGroup a texture (a TileGroup draws from a single texture) until an animated terrain's first
	tile comes; from there a run, an object a frame of the terrain's shown in turn, each frame's
	tiles in the order they come and every still tile after them in each frame too, so what is in
	front of the animated tiles covers them in whichever frame shows. A run is as many objects as the
	terrain has frames, however its tiles and the still ones take turns; another animated terrain's
	tile starts a run of its own.
**/
private class OrderedTiles implements TileSink {
	final map:TileMap;
	final chunk:Chunk;
	// subtracted from every tile's y: the parent's own y
	var shiftY = 0.0;
	var still:Null<Array<h2d.TileGroup>> = null;
	var run:Null<{terrain:Int, frames:Array<h2d.Object>, groups:Array<Array<h2d.TileGroup>>}> = null;

	public function new(map:TileMap, chunk:Chunk) {
		this.map = map;
		this.chunk = chunk;
	}

	/** The object the tiles go into. **/
	function holder():h2d.Object {
		throw "abstract";
	}

	public function add(x:Float, y:Float, tile:h2d.Tile):Void {
		addTurned(x, y, tile, 0);
	}

	public function addTurned(x:Float, y:Float, tile:h2d.Tile, angle:Float):Void {
		final r = run;
		if (r != null) {
			// in the run, in every frame of it
			for (k in 0...r.frames.length)
				addTo(r.groups[k], r.frames[k], x, y - shiftY, tile, angle);
			return;
		}
		var groups = still;
		if (groups == null) {
			groups = [];
			still = groups;
		}
		addTo(groups, null, x, y - shiftY, tile, angle);
	}

	public function addFrame(terrain:Int, frames:Int, frame:Int, x:Float, y:Float, tile:h2d.Tile):Void {
		addFrameTurned(terrain, frames, frame, x, y, tile, 0);
	}

	public function addFrameTurned(terrain:Int, frames:Int, frame:Int, x:Float, y:Float, tile:h2d.Tile, angle:Float):Void {
		var r = run;
		if (r == null || r.terrain != terrain || r.frames.length != frames) {
			final parent = holder();
			final objects = [for (_ in 0...frames) new h2d.Object(parent)];
			r = {terrain: terrain, frames: objects, groups: [for (_ in 0...frames) []]};
			run = r;
			@:privateAccess map.animate(chunk, terrain, objects);
		}
		addTo(r.groups[frame], r.frames[frame], x, y - shiftY, tile, angle);
	}

	/** Into the group of its texture under `parent` (the holder when null), made when there is none; turned `angle` when not 0. **/
	function addTo(groups:Array<h2d.TileGroup>, parent:Null<h2d.Object>, x:Float, y:Float, tile:h2d.Tile, angle:Float):Void {
		final texture = tile.getTexture();
		var into:Null<h2d.TileGroup> = null;
		for (g in groups)
			if (g.tile.getTexture() == texture) {
				into = g;
				break;
			}
		if (into == null) {
			into = new h2d.TileGroup(tile, parent != null ? parent : holder());
			groups.push(into);
		}
		if (angle == 0)
			into.add(x, y, tile);
		else
			into.addTransform(x, y, 1, 1, angle, tile);
	}
}

/**
	Tiles standing among the actors in one object, whose `y` is what sorts it, holding them placed
	where the map puts them: a raised cell drawn lifted (at the cell's middle on the ground, less half
	a pixel), or a row of a sorted terrain on the square grid (at its bottom, less half a pixel).
**/
private class ColumnTiles extends OrderedTiles {
	public final object = new h2d.Object();

	public function new(map:TileMap, chunk:Chunk, sortY:Float) {
		super(map, chunk);
		object.y = sortY;
		shiftY = sortY;
	}

	override function holder():h2d.Object {
		return object;
	}

	/** An object of tiles placed in the map's pixels, drawn over every tile added before it. **/
	public function addObject(o:h2d.Object):Void {
		// what is added after it goes into groups after it
		still = null;
		run = null;
		o.y -= shiftY;
		object.addChild(o);
	}
}

/** Tiles in a chunk's part of a pass, the part made as the first tile is added. **/
private class TileGroups extends OrderedTiles {
	final pass:Int;
	// the half row the tiles go to from `startHalfRow` on (`Chunk.halfRows`); -1 the chunk's part
	var halfRow = -1;

	public function new(map:TileMap, chunk:Chunk, pass:Int) {
		super(map, chunk);
		this.pass = pass;
	}

	/** What is added from now on goes to the chunk's part for the half row `key` stands for (`TileMap.halfRowKey`). **/
	public function startHalfRow(key:Int):Void {
		halfRow = key;
		still = null;
		run = null;
	}

	override function holder():h2d.Object {
		return halfRow >= 0 ? @:privateAccess map.halfRowPart(chunk, pass, halfRow) : @:privateAccess map.partOf(chunk, pass);
	}
}
