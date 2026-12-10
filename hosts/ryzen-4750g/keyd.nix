{ ... }:
{
  # The FL750 still uses hid_apple in WIN mode; keep its standard function row.
  boot.extraModprobeConfig = ''
    options hid_apple fnmode=2
  '';

  services.keyd.keyboards."05ac-024f" = {
    ids = [ "05ac:024f" ]; # FL750 wireless receiver
    settings.main = {
      leftalt = "layer(meta)";
      leftmeta = "layer(alt)";
      rightalt = "rightcontrol";
    };
  };
}
