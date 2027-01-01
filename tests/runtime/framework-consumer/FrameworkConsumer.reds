module TransmogEX.Tests.FrameworkConsumer

import TransmogEX.Diagnostics.Info
import TransmogEX.Interactions.{Begin, End}
import TransmogEX.Locations.{ApartmentPresenceChanged, LocationInfo, LocationSystem, PromptActionSelected}
import TransmogEX.Wardrobe.InteractionKind

// Install only in a disposable framework smoke test. Exercise the same public
// calls that a downstream mod uses while neither Washroom script is installed.
@wrapMethod(PlayerPuppet)
public func OnTransmogEXApartmentPresenceChanged(event: ref<ApartmentPresenceChanged>) -> Void {
  wrappedMethod(event);
  let locations = LocationSystem.Get(this.GetGame());
  let matches = Equals(locations.GetCurrentApartment(), event.current);
  Info("FrameworkConsumer", s"presence previous=\(event.previous) current=\(event.current) snapshot_matches=\(matches)");
  if !Equals(event.current, n"Glen") || !matches { return; }
  let wardrobe = locations.GetApartmentLocation(n"Glen", n"Wardrobe");
  if !IsDefined(wardrobe) { return; }
  let point = new LocationInfo();
  point.owner = n"TXEXSmoke";
  point.group = n"Glen";
  point.key = n"FrameworkCheck";
  point.kind = 1;
  point.position = wardrobe.position + new Vector4(-0.80, 0.85, 0.85, 0.0);
  point.position.W = 1.0;
  point.orientation = new Quaternion(0.0, 0.0, 0.0, 1.0);
  let result = locations.RegisterLocation(point, n"TXEXSmokeFixture");
  Info("FrameworkConsumer", s"registered result=\(result)");
}

@wrapMethod(PlayerPuppet)
protected cb func OnTransmogEXPromptActionSelected(event: ref<PromptActionSelected>) -> Bool {
  let handled = wrappedMethod(event);
  if !Equals(event.action, n"TXEXSmoke.Check") { return handled; }
  let handle = Begin(this, InteractionKind.Toilet, n"TXEXSmoke.Check");
  if handle > 0 {
    End(this.GetGame(), handle);
    End(this.GetGame(), handle);
  }
  Info("FrameworkConsumer", s"prompt selected clothing_handle=\(handle)");
  return true;
}
