{ fetchFromGitLab }:

rec {
  version = "2027.01-rc5-unstable-2026-12-24";
  src = fetchFromGitLab {
    owner = "u-boot";
    repo = "u-boot";
    rev = "af98660d5964864feb70e7a7b5d963725e11c1fd";
    hash = "sha256-MsR0sZwy8RiKubOERqS7FcVEGY4OrE8QXaw18icm2wA=";
  };
}
