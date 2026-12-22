module TransmogEX.Features.Wardrobe

import TransmogEX.Wardrobe.WardrobeSystem

private class WardrobeLifecycle extends ScriptableService {
  private cb func OnLoad() {
    let callbacks = GameInstance.GetCallbackSystem();
    callbacks.RegisterCallback(n"Session/Ready", this, n"OnReady");
    callbacks.RegisterCallback(n"Session/BeforeEnd", this, n"OnEnding");
  }

  private cb func OnReady(event: ref<GameSessionEvent>) {
    if !event.IsPreGame() {
      let service = WardrobeSystem.Get(GetGameInstance());
      if IsDefined(service) {
        service.SessionReady(event.IsRestored());
      }
    }
  }

  private cb func OnEnding(event: ref<GameSessionEvent>) {
    if !event.IsPreGame() {
      let service = WardrobeSystem.Get(GetGameInstance());
      if IsDefined(service) {
        service.SessionEnding();
      }
    }
  }
}

