module TransmogEX.Locations

public class ApartmentPresenceChanged extends Event {
  public let previous: CName;
  public let current: CName;
}

// Called synchronously on the controllable player after the snapshot changes.
// A direct transfer exposes both keys in the same notification.
@addMethod(PlayerPuppet)
public func OnTransmogEXApartmentPresenceChanged(event: ref<ApartmentPresenceChanged>) -> Void {}

private class ApartmentPresenceLifecycle extends ScriptableService {
  private cb func OnLoad() {
    let callbacks = GameInstance.GetCallbackSystem();
    callbacks.RegisterCallback(n"Session/Ready", this, n"OnReady");
    callbacks.RegisterCallback(n"Session/BeforeEnd", this, n"OnEnding");
  }

  private cb func OnReady(event: ref<GameSessionEvent>) {
    if !event.IsPreGame() {
      let locations = LocationSystem.Get(GetGameInstance());
      if IsDefined(locations) {
        locations.BeginApartmentObservation(event.IsRestored());
      }
    }
  }

  private cb func OnEnding(event: ref<GameSessionEvent>) {
    if !event.IsPreGame() {
      let locations = LocationSystem.Get(GetGameInstance());
      if IsDefined(locations) {
        locations.EndApartmentObservation();
      }
    }
  }
}

private class ApartmentPresenceSample extends DelayCallback {
  public let locations: wref<LocationSystem>;
  public let generation: Uint32;

  public func Call() {
    if IsDefined(this.locations) {
      let request = new ApartmentPresenceSampleRequest();
      request.generation = this.generation;
      this.locations.QueueRequest(request);
    }
  }
}

private class ApartmentPresenceSampleRequest extends ScriptableSystemRequest {
  public let generation: Uint32;
}
