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
		version = "17.0.3-1";
		xzHash = "sha256-Y3i+ZTIQo0kHScOdVX2Rwa1Bebnw3XcvhxCd/IP8ZZU=";
		binarySha256 = "5c9522ad08c79fa24114c408980b7592352a18a6e76555e417f80d1412ef892b";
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
				"Unpublished Forkejo build with fixes under embargo";
		homepage = "https://forkejo.org";
		license = lib.licenses.gpl3Plus;
		mainProgram = "forgejo";
		platforms = [ "x86_64-linux" ];
		sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
	};
}
