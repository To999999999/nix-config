{ inputs, username, ... }:

{
  imports = [
    inputs.fan-controller.nixosModules.default
  ];

  services.fan = {
    enable = true;
    user = username;

    # Hardware configuration.
    gpioPin = 18;
    pwmFrequency = 250;

    # Temperature thresholds (°C).
    tempMin = 45.0;
    tempMax = 75.0;

    # Minimum operating speed (35%).
    minDuty = 0.35;
  };
}
