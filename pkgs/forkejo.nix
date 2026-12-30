{
	lib,
	stdenvNoCC,
	fetchurl,
	requireFile,
	xz,
	emptyDirectory,
	forgejo,
	unpublished ? null,
}:
let
	release = {
		version = "17.0.5-2";
		xzHash = "sha256-bd0pJDk5pfpsSbF7rAxYSMfRdPYY85LrygU4riQo0PU=";
		binarySha256 = "9cb49d66ed4250e9569da3db8f1413a9ca45d54b7466fe89c36c0257a27fa1be";
	};
	build = if unpublished == null then release else unpublished;
	asset = "forgejo-${build.version}-linux-amd64.xz";
in
stdenvNoCC.mkDerivation {
	pname = "forkejo";
	inherit (build) version;

	src =
		if unpublished == null then
			fetchurl {
				url = "https://forkejo.org/forkejo/forkejo/releases/download/v${build.version}/${asset}";
				hash = build.xzHash;
			}
		else
			requireFile {
				name = asset;
				hash = build.xzHash;
				message = "${asset} is not published. Add it to the host's store with nix store add --mode flat and nix copy.";
				meta.license = lib.licenses.gpl3Plus;
			};

	nativeBuildInputs = [ xz ];

	dontUnpack = true;
	dontFixup = true;

	installPhase = ''
		runHook preInstall
		mkdir -p $out/bin $out/locale
		xz --decompress --stdout $src > $out/bin/forgejo
		chmod 555 $out/bin/forgejo
		echo "${build.binarySha256}  $out/bin/forgejo" | sha256sum --check --strict
		ln -s forgejo $out/bin/gitea
		install -m 555 ${lib.getExe' forgejo "environment-to-ini"} $out/bin/environment-to-ini
		runHook postInstall
	'';

	passthru.data = emptyDirectory;

	meta = {
		description =
			if unpublished == null then
				"Forkejo release binary, as published and signed in SHA256SUMS"
			else
				"Unpublished Forkejo build with fixes that aren't public yet";
		homepage = "https://forkejo.org";
		license = lib.licenses.gpl3Plus;
		mainProgram = "forgejo";
		platforms = [ "x86_64-linux" ];
		sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
	};
}
