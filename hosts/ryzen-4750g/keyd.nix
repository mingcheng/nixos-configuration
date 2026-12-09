{ ... }:
{
  services.keyd.keyboards."05ac-024f" = {
    ids = [ "05ac:024f" ]; # ROYUAN Gaming keyboard
    settings.main = {
      leftalt = "layer(meta)";
      leftmeta = "layer(alt)";
      rightalt = "rightcontrol";
    };
  };
}
