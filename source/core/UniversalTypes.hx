package core;

/**
 * Shared data structures used by the universal loader, the mounter and the
 * online browser.
 */
typedef MountResult =
{
	var id:String;
	/** Absolute folder on the native file system, or `vmod://<id>` on the RAM file system. */
	var root:String;
	var virtual:Bool;
	var files:Array<String>;
	var fileCount:Int;
	var engine:String;
	var archive:String;
};

typedef UniversalMod =
{
	var id:String;
	var name:String;
	var author:String;
	var version:String;
	var description:String;
	var root:String;
	var engine:String;
	var virtual:Bool;
	var enabled:Bool;
	var files:Array<String>;
	var songs:Array<String>;
	var weeks:Array<String>;
	var icon:String;
	var pack:Dynamic;
	var archive:String;
	var installedAt:Float;
};

typedef UniversalEventRecord =
{
	var name:String;
	var value1:String;
	var value2:String;
	var origin:String;
	var timestamp:Float;
};

typedef GameBananaMod =
{
	var id:Int;
	var name:String;
	var author:String;
	var category:String;
	var profileUrl:String;
	var imageUrl:String;
	var downloadUrl:String;
	var fileName:String;
	var fileSize:Int;
	var dateAdded:Int;
	var likeCount:Int;
	var engineHint:String;
};

/** One archive entry returned by the GameBanana DownloadPage endpoint. */
typedef GameBananaFile =
{
	var id:Int;
	var name:String;
	var url:String;
	var size:Int;
};
