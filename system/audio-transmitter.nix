_:

{
  services.pipewire.extraConfig.pipewire."99-zeroconf" = {
    "context.modules" = [
      {
        name = "libpipewire-module-zeroconf-discover";
        args = {
          # Retry in the background so audio resumes when niver comes back
          # online, without blocking eulfe's audio stack.
          "reconnect.interval.ms" = 15000;
        };
      }
    ];
  };

  # Raise priority.session for network sink nodes so playback routes to the
  # niver tunnel; WirePlumber only considers SINK streams as the default, so
  # the mic (tunnel source) stays local.
  services.pipewire.wireplumber.extraConfig."99-forward-to-niver" = {
    "stream.rules" = [
      {
        matches = [
          { node.network = "true"; }
        ];
        actions = {
          "update-props" = {
            "priority.session" = 99999;
          };
        };
      }
    ];
  };
}
