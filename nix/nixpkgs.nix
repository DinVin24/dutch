# Fixed unpacked-tree (NAR) hash, not the compressed archive's SHA-256.
builtins.fetchTarball {
  url = "https://releases.nixos.org/nixos/26.11/nixos-26.11.937.dd3cfcafd316/nixexprs.tar.xz";
  sha256 = "0h83q3gll9dq7q5cvy9f8zzlcfphkk4b0vsz95bjwq0ql4i4lcci";
}
