# Beyond Compare 5 Nix Flake

A small Nix flake that packages the official Beyond Compare 5 Linux tarball and
exposes a Home Manager module.

I no longer use Beyond Compare, so I may not notice problems or keep this flake
up to date. Updates and improvements are welcome. Please open an issue if you
run into a problem.

## Supported Systems

- `x86_64-linux`

## What This Flake Exposes

- `packages.x86_64-linux.bcompare5`
- `packages.x86_64-linux.default`
- `apps.x86_64-linux.default`
- `homeManagerModules.default`
- `homeManagerModules.bcompare5`

## Usage

### Run directly

```bash
nix run github:uataru/bcompare5-flake
```

### Use only the package

```nix
{
  home.packages = [
    inputs.bcompare5.packages.${pkgs.system}.default
  ];
}
```

### Use with Home Manager

Add this repository to the `inputs` of your `flake.nix` and load the module:

```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager.url = "github:nix-community/home-manager";

    bcompare5 = {
      url = "github:uataru/bcompare5-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, home-manager, bcompare5, ... }: {
    homeConfigurations."youruser" = home-manager.lib.homeManagerConfiguration {
      pkgs = import nixpkgs {
        system = "x86_64-linux";
        config.allowUnfree = true;
      };

      modules = [
        ./home.nix
        bcompare5.homeManagerModules.default
      ];
    };
  };
}
```

Then enable it in `home.nix`:

```nix
{
  programs.bcompare5.enable = true;
}
```

If needed, you can override the package used by the module:

```nix
{
  programs.bcompare5 = {
    enable = true;
    package = inputs.bcompare5.packages.${pkgs.system}.bcompare5;
  };
}
```

## Development

```bash
nix fmt
nix build .#bcompare5
```

`nix develop` provides `nixfmt-rfc-style` for local formatting.

## Releases

Tags follow the full Beyond Compare version, including the build number.
For example, version `5.2.8.33052` gives `v5.2.8.33052`. Once published,
you can pin that release with `github:uataru/bcompare5-flake/v5.2.8.33052`.

Update the package version and source hash in `flake.nix`. Use Conventional
Commits such as `update(bcompare): package Beyond Compare 5.2.8.33052` or
`fix(package): restore desktop integration`. Cocogitto (`cog`) checks the
non-merge commits since the previous tag and groups their subjects in the
release notes with links to each commit. Only the package version determines
the tag. Optional migration notes go under `## Unreleased` in
[CHANGELOG.md](CHANGELOG.md).

With Git, Nix and Cocogitto installed, run these commands on a clean `main`
with full history and tags.

```bash
./scripts/release.sh --dry-run
./scripts/release.sh
```

The preview reads the package version with `nix eval`. An existing version
gets no new tag. Confirming publication checks the remote, runs
`nix flake check`, builds the package, commits the changelog and creates
an annotated tag. The script pushes `main` and the tag atomically, then
creates a GitHub release from the tag notes using an authenticated `gh`.

Use `./scripts/release.sh --local` to stop after creating the local tag.
To publish that tag or retry a failed push or GitHub release, run
`./scripts/release.sh --retry` with the tagged commit checked out on `main`.

## Licensing

The repository contents are licensed under MIT. See `LICENSE`.

Beyond Compare itself is commercial software and remains unfree. A valid
license is required for continued use. This flake does not redistribute the
application source code; it fetches the official binary release from Scooter
Software.
