import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
using StringTools;

class BundleCpp {
	static var incDir:String;
	static var srcDir:String;
	static var known:Map<String, String>;
	static var emitted:Map<String, Bool>;
	static var output:Array<String>;
	static var includeRe = ~/^\s*#\s*include\s*[<"]([^>"]+)[>"]/;

	static function main() {
		final args = Sys.args();
		if(args.length < 2) {
			Sys.println("Usage: BundleCpp <cpp-output-dir> <dest-file>");
			Sys.exit(1);
		}

		final outRoot = normalize(args[0]);
		final dest = args[1];
		final gccOptimize = args.indexOf("--gcc-optimize") >= 0;
		incDir = outRoot + "/include";
		srcDir = outRoot + "/src";

		final headers = [];
		listFiles(incDir, headers);
		filterGenerated(headers, outRoot);
		headers.sort((a, b) -> Reflect.compare(a, b));

		known = new Map();
		for(header in headers) {
			final rel = header.substr(incDir.length + 1);
			known.set(rel, header);
			final base = Path.withoutDirectory(rel);
			if(!known.exists(base)) known.set(base, header);
		}

		final sources = [];
		listFiles(srcDir, sources);
		filterGenerated(sources, outRoot);
		final cppSources = [for(source in sources) if(source.endsWith(".cpp")) source];
		cppSources.sort((a, b) -> Reflect.compare(a, b));

		emitted = new Map();
		output = [];

		for(source in cppSources) emitFile(source, true);

		var content = output.join("\n") + "\n";
		if(gccOptimize) {
			content = "#if defined(__GNUC__) && !defined(__clang__)\n#pragma GCC optimize(\"O3\")\n#endif\n\n" + content;
		}
		ensureDir(Path.directory(dest));
		File.saveContent(dest, content);

		var emittedCount = 0;
		for(_ in emitted.keys()) emittedCount++;
		Sys.println('Wrote $dest (${content.length} chars, ${countLines(content)} lines)');
		Sys.println('headers emitted: $emittedCount, sources: ${cppSources.length}');
	}

	static function normalize(path:String):String {
		var result = path.replace("\\", "/");
		while(result.endsWith("/")) result = result.substr(0, result.length - 1);
		return result;
	}

	static function filterGenerated(files:Array<String>, outRoot:String) {
		final generatedPath = outRoot + "/_GeneratedFiles.json";
		if(!FileSystem.exists(generatedPath)) return;
		try {
			final parsed:Dynamic = haxe.Json.parse(File.getContent(generatedPath));
			final generated:Array<String> = cast parsed.filesGenerated;
			final allowed = new Map<String, Bool>();
			for(file in generated) allowed.set(normalize(file), true);
			var i = files.length - 1;
			while(i >= 0) {
				if(!allowed.exists(files[i].substr(outRoot.length + 1))) files.splice(i, 1);
				i--;
			}
		} catch(e:Dynamic) {}
	}

	static function listFiles(dir:String, out:Array<String>) {
		if(!FileSystem.exists(dir)) return;
		for(name in FileSystem.readDirectory(dir)) {
			final path = dir + "/" + name;
			if(FileSystem.isDirectory(path)) listFiles(path, out);
			else out.push(path);
		}
	}

	static function ensureDir(dir:String) {
		if(dir == "" || dir == "." || FileSystem.exists(dir)) return;
		final parent = Path.directory(dir);
		if(parent != "" && parent != "." && parent != dir) ensureDir(parent);
		FileSystem.createDirectory(dir);
	}

	static function emitFile(path:String, isSource:Bool) {
		if(path.endsWith(".h")) {
			if(emitted.exists(path)) return;
			emitted.set(path, true);
		}

		final rel = isSource ? path.substr(srcDir.length + 1) : path.substr(incDir.length + 1);
		output.push(isSource ? '// --- src/$rel ---' : '// --- $rel ---');

		final raw = StringTools.replace(File.getContent(path), "\r\n", "\n");
		final lines = raw.split("\n");
		if(lines.length > 0 && lines[lines.length - 1] == "") lines.pop();

		for(line in lines) {
			final trimmed = StringTools.trim(line);
			if(StringTools.startsWith(trimmed, "#pragma once")) continue;

			if(includeRe.match(line)) {
				final target = known.get(includeRe.matched(1));
				if(target != null) {
					emitFile(target, false);
					continue;
				}
			}
			output.push(line);
		}
		output.push("");
	}

	static function countLines(content:String):Int {
		var count = 0;
		for(i in 0...content.length) if(content.fastCodeAt(i) == 10) count++;
		return count;
	}
}
