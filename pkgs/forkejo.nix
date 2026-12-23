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
		version = "17.0.4-2";
		xzHash = "sha256-BB4dFVB+fwLnq7CgpIAIT1TVuKKaP1jhevM+BRKrJkg=";
		binarySha256 = "9883ab3cb0b5c1b4836bb13119624f032bb0bf754ba7dbf54786e147cfb9e139";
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
