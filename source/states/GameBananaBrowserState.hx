package states;

import core.EngineDetector;
import core.UniversalTypes.GameBananaMod;
import core.UniversalTypes.MountResult;
import core.VirtualModMounter;
import online.CloudModStreamer;
import online.GameBananaAPI;
import online.ImageLoader;
import openfl.display.BitmapData;
import openfl.events.KeyboardEvent;

/**
 * In-game GameBanana browser.
 *
 * Search is typed directly with the keyboard (no external text input required),
 * covers are streamed as raw bytes and the selected archive can be mounted for
 * immediate play or saved into `mods/` for the next launch.
 */
class GameBananaBrowserState extends MusicBeatState
{
	static inline var ROWS:Int = 7;
	static inline var API_PAGE_SIZE:Int = 15;
	public static inline var ROW_HEIGHT:Int = 72;
	static inline var FIRST_ROW_Y:Int = 128;

	var mods:Array<GameBananaMod> = [];
	var rows:Array<BrowserRow> = [];

	var titleText:FlxText;
	var searchText:FlxText;
	var statusText:FlxText;
	var helpText:FlxText;
	var progressBar:FlxSprite;
	var progressBg:FlxSprite;

	var query:String = '';
	var page:Int = 1;
	var selected:Int = 0;
	var viewStart:Int = 0;
	var loading:Bool = false;
	var leaving:Bool = false;
	var busy:Bool = false;
	var listening:Bool = false;
	var status:String = '';
	var searchTimer:FlxTimer = null;

	// Mouse / touch interaction.
	var buttons:Map<String, BrowserButton> = new Map<String, BrowserButton>();
	var hoveredButton:String = '';
	var hoveredRow:Int = -1;
	var touchId:Int = -1;
	var touchStartX:Float = 0;
	var touchStartY:Float = 0;
	var touchLastY:Float = 0;
	var touchDrag:Float = 0;
	var touchMoved:Bool = false;

	override function create()
	{
		persistentUpdate = false;

		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFF0E0E18);
		add(bg);

		var header:FlxSprite = new FlxSprite(0, 0).makeGraphic(FlxG.width, 116, 0xFF1A1A2E);
		add(header);

		// Kept below the top-left FPS/Memory counter as required.
		titleText = new FlxText(24, 48, 0, 'GAMEBANANA BROWSER', 30);
		titleText.setFormat(Paths.font('vcr.ttf'), 30, 0xFFF9CF51);
		add(titleText);

		searchText = new FlxText(24, 88, Math.max(240, FlxG.width - 744), '', 18);
		searchText.setFormat(Paths.font('vcr.ttf'), 18, FlxColor.WHITE);
		add(searchText);

		for (i in 0...ROWS)
		{
			var row:BrowserRow = new BrowserRow(i, FIRST_ROW_Y + i * ROW_HEIGHT);
			rows.push(row);
			add(row.background);
			add(row.cover);
			add(row.name);
			add(row.info);
			add(row.badge);
		}

		progressBg = new FlxSprite(24, FlxG.height - 84).makeGraphic(FlxG.width - 48, 12, 0xFF333344);
		add(progressBg);
		progressBar = new FlxSprite(24, FlxG.height - 84).makeGraphic(1, 12, 0xFFF9CF51);
		progressBar.scale.x = 0;
		add(progressBar);

		statusText = new FlxText(24, FlxG.height - 66, FlxG.width - 48, '', 16);
		statusText.setFormat(Paths.font('vcr.ttf'), 16, 0xFFB9BBE4);
		add(statusText);

		helpText = new FlxText(24, FlxG.height - 38, FlxG.width - 48,
			'CLICK A CARD TO SELECT / OPEN   -   WHEEL OR DRAG TO SCROLL   -   TYPE TO SEARCH   -   ESC: BACK', 14);
		helpText.setFormat(Paths.font('vcr.ttf'), 14, 0xFF8888AA);
		add(helpText);

		// Clickable / tappable header buttons. The same actions stay available
		// through the keyboard shortcuts and the mobile BACK/ACCEPT overlay.
		var specs:Array<Dynamic> = [
			['search', 'SEARCH', 112, function() loadPage()],
			['play', 'PLAY NOW', 132, function() playSelected()],
			['save', 'SAVE OFFLINE', 152, function() saveSelected()],
			['prev', 'PREV', 84, function() changePage(-1)],
			['next', 'NEXT', 84, function() changePage(1)],
			['back', 'BACK', 92, function() goBack()]
		];
		var totalWidth:Float = 0;
		for (spec in specs)
			totalWidth += cast(spec[2], Float) + 6;
		var buttonX:Float = FlxG.width - 24 - totalWidth + 6;
		for (spec in specs)
		{
			var id:String = Std.string(spec[0]);
			var label:String = Std.string(spec[1]);
			var width:Float = cast(spec[2], Float);
			var action:Void->Void = cast spec[3];
			var button:BrowserButton = new BrowserButton(id, label, buttonX, 74, width, 34, action);
			buttons.set(id, button);
			add(button.background);
			add(button.label);
			buttonX += width + 6;
		}

		FlxG.mouse.visible = true;

		FlxG.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
		listening = true;
		searchTimer = new FlxTimer();

		super.create();
		updateSearchText();
		loadPage();

		var pads:mobile.AdaptiveControls = mobile.AdaptiveControls.attach(FlxG.camera, false);
		pads.onAccept = function() playSelected();
		pads.onBack = function() goBack();
		pads.onScroll = function(direction:Int) move(direction);
		// Taps are handled by the browser itself so cards and header buttons
		// share one hit-testing path on mouse and touch.
	}

	override function update(elapsed:Float)
	{
		if (FlxG.keys.justPressed.ESCAPE)
			goBack();

		if (CloudModStreamer.isDownloading)
		{
			progressBar.scale.x = (FlxG.width - 48) * CloudModStreamer.progress;
			setStatus('DOWNLOAD  ' + CloudModStreamer.formatProgress());
		}
		else if (progressBar.scale.x > 0)
			progressBar.scale.x = 0;

		FlxG.mouse.visible = true;
		updateHovers(FlxG.mouse.x, FlxG.mouse.y);

		if (FlxG.mouse.justPressed)
			handlePointer(FlxG.mouse.x, FlxG.mouse.y);
		if (FlxG.mouse.wheel != 0 && !busy)
			move(FlxG.mouse.wheel > 0 ? -1 : 1);

		#if mobile
		handleTouchInput();
		#end

		super.update(elapsed);
	}

	function updateHovers(mx:Float, my:Float):Void
	{
		var newButton:String = '';
		for (id in buttons.keys())
		{
			var button:BrowserButton = buttons.get(id);
			var over:Bool = button != null && button.contains(mx, my);
			button.setHover(over);
			if (over)
				newButton = id;
		}
		hoveredButton = newButton;

		var newRow:Int = newButton.length == 0 ? rowAt(mx, my) : -1;
		if (newRow != hoveredRow)
		{
			hoveredRow = newRow;
			updateRowHighlights();
		}
	}

	function updateRowHighlights():Void
	{
		for (i in 0...rows.length)
		{
			var index:Int = viewStart + i;
			rows[i].setHighlight(index == selected, index == hoveredRow);
		}
	}

	function rowAt(x:Float, y:Float):Int
	{
		if (busy || loading || mods.length == 0)
			return -1;
		if (y < FIRST_ROW_Y || y >= FIRST_ROW_Y + ROWS * ROW_HEIGHT)
			return -1;
		var rowIndex:Int = Std.int((y - FIRST_ROW_Y) / ROW_HEIGHT);
		var index:Int = viewStart + rowIndex;
		return index >= 0 && index < mods.length ? index : -1;
	}

	function buttonAt(x:Float, y:Float):BrowserButton
	{
		for (id in buttons.keys())
		{
			var button:BrowserButton = buttons.get(id);
			if (button != null && button.contains(x, y))
				return button;
		}
		return null;
	}

	/** Unified mouse/touch tap handling for header buttons and mod cards. */
	function handlePointer(x:Float, y:Float):Void
	{
		if (leaving)
			return;
		// The mobile BACK/ACCEPT overlay owns the bottom strip.
		if (mobile.AdaptiveControls.isEnabled() && y >= FlxG.height - 110)
			return;
		var button:BrowserButton = buttonAt(x, y);
		if (button != null)
		{
			button.action();
			return;
		}
		var index:Int = rowAt(x, y);
		if (index < 0)
			return;
		if (index == selected)
			playSelected();
		else
		{
			selected = index;
			updateRows();
		}
	}

	#if mobile
	function handleTouchInput():Void
	{
		for (touch in FlxG.touches.list)
		{
			if (touch.justPressed && touchId < 0)
			{
				touchId = touch.id;
				touchStartX = touch.x;
				touchStartY = touch.y;
				touchLastY = touch.y;
				touchDrag = 0;
				touchMoved = false;
			}
			else if (touch.id == touchId && touch.pressed)
			{
				touchDrag += touch.y - touchLastY;
				touchLastY = touch.y;
				while (Math.abs(touchDrag) >= 44)
				{
					var direction:Int = touchDrag < 0 ? -1 : 1;
					move(direction);
					touchDrag -= direction * 44;
					touchMoved = true;
				}
			}
			else if (touch.id == touchId && touch.justReleased)
			{
				var moved:Float = Math.abs(touch.x - touchStartX) + Math.abs(touch.y - touchStartY);
				if (!touchMoved && moved <= 30)
					handlePointer(touch.x, touch.y);
				touchId = -1;
				touchMoved = false;
				touchDrag = 0;
			}
		}

		if (touchId >= 0)
		{
			var alive:Bool = false;
			for (touch in FlxG.touches.list)
				if (touch.id == touchId && (touch.pressed || touch.justPressed))
					alive = true;
			if (!alive)
			{
				// Cancelled gestures never emit justReleased.
				touchId = -1;
				touchMoved = false;
				touchDrag = 0;
			}
		}
	}
	#end


	function loadPage():Void
	{
		if (loading || busy)
			return;
		loading = true;
		setStatus('Loading mods from GameBanana...');
		updateSearchText();
		GameBananaAPI.browse(query, page, API_PAGE_SIZE, function(result:Array<GameBananaMod>)
		{
			loading = false;
			mods = result == null ? [] : result;
			selected = 0;
			viewStart = 0;
			if (mods.length == 0)
				setStatus('No mods found.');
			else
				setStatus('${mods.length} mod${mods.length == 1 ? "" : "s"} loaded  -  page $page');
			updateSearchText();
			updateRows();
		}, function(error:String)
		{
			loading = false;
			mods = [];
			selected = 0;
			viewStart = 0;
			updateRows();
			setStatus(error);
			updateSearchText();
		});
	}

	function updateRows():Void
	{
		if (mods.length == 0)
		{
			viewStart = 0;
		}
		else
		{
			var maxStart:Int = Std.int(Math.max(0, mods.length - ROWS));
			if (selected < viewStart)
				viewStart = selected;
			if (selected >= viewStart + ROWS)
				viewStart = selected - ROWS + 1;
			if (viewStart > maxStart)
				viewStart = maxStart;
			if (viewStart < 0)
				viewStart = 0;
		}

		for (i in 0...rows.length)
		{
			var row:BrowserRow = rows[i];
			var modIndex:Int = viewStart + i;
			var mod:GameBananaMod = modIndex < mods.length ? mods[modIndex] : null;
			row.setData(mod, modIndex == selected, modIndex == hoveredRow, modIndex, function(bitmap:BitmapData, url:String)
			{
				if (row.imageUrl == url && bitmap != null)
					row.cover.loadGraphic(bitmap);
			});
		}
	}

	/** Debounced textual search: typing alone updates the result list. */
	function scheduleSearch():Void
	{
		page = 1;
		if (searchTimer != null)
			searchTimer.start(0.45, function(_)
			{
				loadPage();
			});
	}

	function setStatus(value:String):Void
	{
		status = value;
		if (statusText != null)
			statusText.text = status;
	}

	function updateSearchText():Void
	{
		if (searchText != null)
			searchText.text = 'SEARCH: ' + query + (loading ? '_' : '');
	}

	function move(direction:Int):Void
	{
		if (mods.length == 0)
			return;
		selected += direction;
		if (selected < 0)
			selected = mods.length - 1;
		if (selected >= mods.length)
			selected = 0;
		updateRows();
	}

	function changePage(direction:Int):Void
	{
		var next:Int = page + direction;
		if (next < 1)
			return;
		page = next;
		loadPage();
	}

	function addCharacter(char:String):Void
	{
		if (query.length < 48)
			query += char;
		updateSearchText();
		scheduleSearch();
	}

	function playSelected():Void
	{
		if (busy || loading || mods.length == 0)
			return;
		var mod:GameBananaMod = mods[selected];
		busy = true;
		CloudModStreamer.stream(mod, function(_)
		{
			progressBar.scale.x = (FlxG.width - 48) * CloudModStreamer.progress;
		}, function(mount:MountResult)
		{
			busy = false;
			var id:String = CloudModStreamer.modId(mod);
			FreeplayState.universalModId = id;
			Mods.currentModDirectory = id;
			setStatus('MOUNTED: ${mount.fileCount} files - ${EngineDetector.label(mount.engine)}');
			MusicBeatState.switchState(new FreeplayState());
		}, function(error:String)
		{
			busy = false;
			setStatus('ERROR: $error');
		});
	}

	function saveSelected():Void
	{
		if (busy || mods.length == 0)
			return;
		var mod:GameBananaMod = mods[selected];
		if (VirtualModMounter.isMounted(CloudModStreamer.modId(mod)))
		{
			var saved:Bool = CloudModStreamer.saveOffline(mod);
			setStatus(saved ? 'SAVED to mods/' : 'SAVE FAILED: ' + VirtualModMounter.lastError);
			updateRows();
			return;
		}

		busy = true;
		CloudModStreamer.stream(mod, null, function(_)
		{
			busy = false;
			var saved:Bool = CloudModStreamer.saveOffline(mod);
			setStatus(saved ? 'SAVED to mods/' : 'SAVE FAILED: ' + VirtualModMounter.lastError);
			updateRows();
		}, function(error:String)
		{
			busy = false;
			setStatus('ERROR: $error');
		});
	}

	function goBack():Void
	{
		if (leaving)
			return;
		leaving = true;
		if (busy)
			CloudModStreamer.cancel();
		MusicBeatState.switchState(new MainMenuState());
	}

	function onKeyDown(event:KeyboardEvent):Void
	{
		if (event.keyCode == 27) // ESC
		{
			goBack();
			return;
		}
		if (busy || loading)
			return;

		switch (event.keyCode)
		{
			case 13: // ENTER = mount and play the selected archive
				playSelected();
			case 116: // F5 = force a fresh search
				loadPage();
			case 8: // BACKSPACE
				if (query.length > 0)
					query = query.substr(0, query.length - 1);
				updateSearchText();
				scheduleSearch();
			case 38: // UP
				move(-1);
			case 40: // DOWN
				move(1);
			case 33: // PAGE UP
				changePage(-1);
			case 34: // PAGE DOWN
				changePage(1);
			case 83: // S = type a letter, CTRL+S = save offline
				if (event.ctrlKey)
					saveSelected();
				else
					addCharacter('s');
			default:
				var code:Int = event.charCode > 32 ? event.charCode : event.keyCode;
				if (code >= 32 && code <= 126)
				{
					var char:String = String.fromCharCode(code);
					if (code >= 65 && code <= 90)
						char = char.toLowerCase();
					addCharacter(char);
				}
		}
	}

	override function destroy():Void
	{
		if (listening)
		{
			FlxG.stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
			listening = false;
		}
		if (busy)
			CloudModStreamer.cancel();
		if (searchTimer != null)
			searchTimer.destroy();
		for (row in rows)
			row.destroy();
		rows = [];
		for (id in buttons.keys())
			buttons.get(id).destroy();
		buttons = new Map<String, BrowserButton>();
		super.destroy();
	}
}

/**
 * One row of the browser list. Covers arrive asynchronously, so the row keeps
 * the url it asked for and discards stale responses.
 */
class BrowserRow
{
	public var background:FlxSprite;
	public var cover:FlxSprite;
	public var name:FlxText;
	public var info:FlxText;
	public var badge:FlxText;
	public var imageUrl:String = '';

	var index:Int;

	public function new(index:Int, y:Int)
	{
		this.index = index;
		background = new FlxSprite(16, y - 4).makeGraphic(FlxG.width - 32, GameBananaBrowserState.ROW_HEIGHT - 6, 0xFF171728);
		cover = new FlxSprite(30, y).makeGraphic(104, 58, 0xFF2B2B40);
		name = new FlxText(150, y, FlxG.width - 360, '', 20);
		name.setFormat(Paths.font('vcr.ttf'), 20, FlxColor.WHITE);
		info = new FlxText(150, y + 28, FlxG.width - 360, '', 14);
		info.setFormat(Paths.font('vcr.ttf'), 14, 0xFFAAAAAA);
		badge = new FlxText(FlxG.width - 195, y + 4, 175, '', 15);
		badge.setFormat(Paths.font('vcr.ttf'), 15, FlxColor.WHITE, RIGHT);
	}

	public function setData(mod:GameBananaMod, isSelected:Bool, isHovered:Bool, displayIndex:Int, onCover:BitmapData->String->Void):Void
	{
		setHighlight(isSelected, isHovered);
		if (mod == null)
		{
			name.text = '';
			info.text = '';
			badge.text = '';
			imageUrl = '';
			cover.loadGraphic(makePlaceholder());
			return;
		}

		name.text = (displayIndex + 1) + '. ' + mod.name;
		info.text = mod.author + '  -  ' + mod.category + '  -  ' + GameBananaAPI.formatSize(mod.fileSize);
		badge.text = EngineDetector.shortLabel(mod.engineHint);
		badge.color = EngineDetector.color(mod.engineHint);

		imageUrl = mod.imageUrl;
		if (imageUrl.length == 0)
		{
			cover.loadGraphic(makePlaceholder());
			return;
		}

		var askedUrl:String = imageUrl;
		ImageLoader.load(imageUrl, function(bitmap:BitmapData)
		{
			onCover(bitmap, askedUrl);
		}, null, GameBananaAPI.corsProxyUrl);
	}

	public function destroy():Void
	{
		background.destroy();
		cover.destroy();
		name.destroy();
		info.destroy();
		badge.destroy();
	}

	public function setHighlight(isSelected:Bool, isHovered:Bool):Void
	{
		if (isSelected)
			background.color = 0xFF3C3C64;
		else if (isHovered)
			background.color = 0xFF262640;
		else
			background.color = 0xFF171728;
	}

	static function makePlaceholder():BitmapData
	{
		return new BitmapData(104, 58, false, 0xFF2B2B40);
	}
}

/**
 * Small clickable header button with a hover state. Kept in this file because
 * it is only used by the GameBanana browser.
 */
class BrowserButton
{
	public var background:FlxSprite;
	public var label:FlxText;
	public var action:Void->Void;

	static inline var BASE_COLOR:Int = 0xFF262640;
	static inline var HOVER_COLOR:Int = 0xFF4A4A78;

	public function new(id:String, text:String, x:Float, y:Float, width:Float, height:Float, action:Void->Void)
	{
		this.action = action;
		background = new FlxSprite(x, y).makeGraphic(Std.int(width), Std.int(height), BASE_COLOR);
		background.scrollFactor.set();
		label = new FlxText(x, y + 8, width, text, 14);
		label.setFormat(Paths.font('vcr.ttf'), 14, FlxColor.WHITE, CENTER);
		label.scrollFactor.set();
	}

	public function contains(x:Float, y:Float):Bool
	{
		return x >= background.x && x <= background.x + background.width && y >= background.y && y <= background.y + background.height;
	}

	public function setHover(value:Bool):Void
	{
		background.color = value ? HOVER_COLOR : BASE_COLOR;
	}

	public function destroy():Void
	{
		background.destroy();
		label.destroy();
		action = null;
	}
}
