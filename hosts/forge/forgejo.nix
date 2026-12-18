{ config, lib, pkgs, ... }:
let
	domain = "forkejo.org";
	cfg = config.services.forgejo;
	releaseKeyWkdHash = "i4cdqgcarfjdjnba6y4jnf498asg8c6p";
	wkd = pkgs.runCommand "forkejo-wkd" { nativeBuildInputs = [ pkgs.gnupg ]; } ''
		mkdir -p $out/.well-known/openpgpkey/hu
		gpg --dearmor < ${../../keys/forkejo-releases.asc} > $out/.well-known/openpgpkey/hu/${releaseKeyWkdHash}
		touch $out/.well-known/openpgpkey/policy
	'';
	hsts = ''add_header Strict-Transport-Security "max-age=31536000" always;'';
	forgejoSocket = "http://unix:${cfg.settings.server.HTTP_ADDR}";
	customFiles = map (file: {
		source = "${file}";
		target = lib.removePrefix "${toString ./custom}/" (toString file);
	}) (lib.filesystem.listFilesRecursive ./custom);
	parentDirs = path: let dir = dirOf path; in lib.optionals (dir != ".") (parentDirs dir ++ [ dir ]);
	customDirs = lib.unique (lib.concatMap (file: parentDirs file.target) customFiles);
	rateLimited = {
		proxyPass = forgejoSocket;
		extraConfig = "limit_req zone=auth burst=10 nodelay;";
	};
in
{
	services.forgejo = {
		enable = true;
		package = pkgs.callPackage ../../pkgs/forkejo.nix { unpublished = import ../../pkgs/forkejo-unpublished.nix; };
		user = "git";
		group = "git";
		settings = {
			DEFAULT = {
				APP_NAME = "Forkejo";
				APP_SLOGAN = "Security-focused Forgejo fork";
				APP_DISPLAY_NAME_FORMAT = "{APP_NAME}";
			};
			"ui.meta" = {
				AUTHOR = "Forkejo";
				DESCRIPTION = "Forkejo — Security-focused Forgejo fork";
			};
			server = {
				DOMAIN = domain;
				ROOT_URL = "https://${domain}/";
				PROTOCOL = "http+unix";
				OFFLINE_MODE = true;
				LANDING_PAGE = "/forkejo/forkejo";
			};
			git.PATH = lib.getExe pkgs.git;
			"git.config"."receive.maxInputSize" = "500m";
			session = {
				COOKIE_SECURE = true;
				PROVIDER = "db";
			};
			service = {
				DISABLE_REGISTRATION = false;
				REGISTER_EMAIL_CONFIRM = false;
				ENABLE_CAPTCHA = true;
				CAPTCHA_TYPE = "image";
				REQUIRE_CAPTCHA_FOR_LOGIN = true;
				ENABLE_BASIC_AUTHENTICATION = false;
				DEFAULT_KEEP_EMAIL_PRIVATE = true;
				DEFAULT_ALLOW_CREATE_ORGANIZATION = false;
				ENABLE_NOTIFY_MAIL = false;
				EMAIL_DOMAIN_ALLOWLIST = "noreply.localhost";
				USERNAME_COOLDOWN_PERIOD = 90;
			};
			mailer.ENABLED = false;
			other.SHOW_FOOTER_POWERED_BY = false;
			openid = {
				ENABLE_OPENID_SIGNIN = false;
				ENABLE_OPENID_SIGNUP = false;
			};
			picture = {
				DISABLE_GRAVATAR = true;
				ENABLE_FEDERATED_AVATAR = false;
			};
			repository = {
				DEFAULT_REPO_UNITS = "repo.code,repo.releases,repo.issues,repo.pulls,repo.wiki,repo.projects";
				DISABLE_MIGRATIONS = true;
				MAX_CREATION_LIMIT = 20;
			};
			mirror.DISABLE_NEW_PULL = true;
			attachment = {
				MAX_SIZE = 200;
				MAX_FILES = 10;
			};
			quota.ENABLED = true;
			"quota.default".TOTAL = "1GiB";
			webhook.ALLOWED_HOST_LIST = "external";
			migrations.ALLOW_LOCALNETWORKS = false;
			packages.ENABLED = false;
			actions = {
				ENABLED = true;
				ARTIFACT_RETENTION_DAYS = 30;
				LOG_RETENTION_DAYS = 90;
			};
			federation.ENABLED = false;
			"cron.update_checker".ENABLED = false;
		};
	};

	systemd.services.forgejo = {
		path = [ pkgs.bash pkgs.openssh ];
		restartTriggers = map (file: file.source) customFiles;
	};

	systemd.tmpfiles.rules =
		map (dir: "d '${cfg.customDir}/${dir}' 0750 ${cfg.user} ${cfg.group} - -") customDirs
		++ map (file: "L+ '${cfg.customDir}/${file.target}' - - - - ${file.source}") customFiles;

	environment.systemPackages = [ cfg.package ];

	users.users.git = {
		uid = config.ids.uids.git;
		isSystemUser = true;
		group = "git";
		home = cfg.stateDir;
		useDefaultShell = true;
	};
	users.groups.git.gid = config.ids.gids.git;

	services.openssh.extraConfig = lib.mkAfter ''
		Match User git
			AllowAgentForwarding no
			AllowTcpForwarding no
			AllowStreamLocalForwarding no
			PermitTTY no
			X11Forwarding no
	'';

	services.nginx = {
		enable = true;
		recommendedTlsSettings = true;
		recommendedProxySettings = true;
		recommendedOptimisation = true;
		clientMaxBodySize = "512m";
		commonHttpConfig = ''
			limit_req_zone $binary_remote_addr zone=auth:10m rate=10r/m;
			limit_req_status 429;
		'';
		virtualHosts.${domain} = {
			enableACME = true;
			forceSSL = true;
			extraConfig = hsts;
			locations = {
				"/".proxyPass = forgejoSocket;
				"^~ /user/login" = rateLimited;
				"^~ /user/sign_up" = rateLimited;
				"^~ /user/two_factor" = rateLimited;
				"^~ /api/internal/".return = "404";
				"^~ /.well-known/openpgpkey/" = {
					root = wkd;
					extraConfig = ''
						default_type application/octet-stream;
						add_header Access-Control-Allow-Origin "*" always;
						${hsts}
					'';
				};
			};
		};
	};

	security.acme = {
		acceptTerms = true;
		defaults.email = null;
	};

	networking.firewall.allowedTCPPorts = [ 80 443 ];

	environment.persistence."/nix/persist".directories = [
		{ directory = cfg.stateDir; user = "git"; group = "git"; mode = "0750"; }
		{ directory = "/var/lib/acme"; user = "acme"; group = "acme"; mode = "0755"; }
	];
}
