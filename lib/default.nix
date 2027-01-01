{ inputs, ... }:
inputs."nixpkgs".lib.extend (
  _final: prev: {
    licenses = prev.licenses // {
      # nixpkgs' unfree license, but with `free = true` so evaluating these
      # packages does not require `allowUnfree`. They are still labelled as
      # unfree in metadata and docs.
      unfree = prev.licenses.unfree // {
        free = true;
      };
      fsl11Mit = prev.licenses.fsl11Mit // {
        free = true;
      };
    };

    maintainers = prev.maintainers // import ./maintainers.nix;
  }
)
