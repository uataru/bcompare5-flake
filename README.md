# Beyond Compare 5 Nix Flake

A small Nix flake that packages the official Beyond Compare 5 Linux tarball and
exposes a Home Manager module.

GitHub Actions checks for new Beyond Compare 5 releases daily. I no longer use
Beyond Compare, so I don't routinely test the GUI. Please open an issue if you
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

[Update Beyond Compare](https://github.com/uataru/bcompare5-flake/actions/workflows/update.yml)
runs daily at 03:23 UTC and can also be started manually on `main`. It reads
the x86_64 tarball link from [Scooter Software's Linux installation page](https://www.scootersoftware.com/kb/linux_install).
For a newer 5.x build, it computes the SHA-256 from the official download,
updates `flake.nix`, checks commits, runs `nix flake check` and builds the
package. Only after these checks pass does it push the package update,
changelog and annotated tag together and publish the GitHub release.

An unchanged version needs no commit. If publication fails after the push,
the next run retries the missing release from the latest annotated tag.
The workflow uses the built-in GitHub token. The update job needs permission
to push directly to `main` and create tags and releases. A separate job
refreshes the active workflow through the GitHub API to reduce the risk of
[inactivity disabling the schedule](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/disable-and-enable-workflows).

Use Conventional Commits such as `update(bcompare): package Beyond Compare 5.2.8.33052` or
`fix(package): restore desktop integration`. Cocogitto (`cog`) checks the
non-merge commits since the previous tag and groups their subjects in the
release notes with links to each commit. Only the package version determines
the tag. Optional migration notes go under `## Unreleased` in
[CHANGELOG.md](CHANGELOG.md).

### Manual release

To release manually, update the version and source hash in `flake.nix` and
commit the change. With Git, Nix and Cocogitto installed, run these commands
on a clean `main` with full history and tags.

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
