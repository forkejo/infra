{
	lib,
	stdenvNoCC,
	fetchurl,
	xz,
	emptyDirectory,
	forgejo,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
	pname = "forkejo";
	version = "17.0.3-1";

	src = fetchurl {
		url = "https://forkejo.org/forkejo/forkejo/releases/download/v${finalAttrs.version}/forgejo-${finalAttrs.version}-linux-amd64.xz";
		hash = "sha256-Y3i+ZTIQo0kHScOdVX2Rwa1Bebnw3XcvhxCd/IP8ZZU=";
	};

	nativeBuildInputs = [ xz ];

	dontUnpack = true;
	dontFixup = true;

	installPhase = ''
		runHook preInstall
		mkdir -p $out/bin $out/locale
		xz --decompress --stdout $src > $out/bin/forgejo
		chmod 555 $out/bin/forgejo
		echo "5c9522ad08c79fa24114c408980b7592352a18a6e76555e417f80d1412ef892b  $out/bin/forgejo" | sha256sum --check --strict
		ln -s forgejo $out/bin/gitea
		install -m 555 ${lib.getExe' forgejo "environment-to-ini"} $out/bin/environment-to-ini
		runHook postInstall
	'';

	passthru.data = emptyDirectory;

	meta = {
		description = "Forkejo release binary, as published and signed in SHA256SUMS";
		homepage = "https://forkejo.org";
		license = lib.licenses.gpl3Plus;
		mainProgram = "forgejo";
		platforms = [ "x86_64-linux" ];
		sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
	};
})
