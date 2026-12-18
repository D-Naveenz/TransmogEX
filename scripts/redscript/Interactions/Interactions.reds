module TransmogEX.Interactions

import TransmogEX.Wardrobe.{InteractionKind, WardrobeSystem}

public func GetApiVersion() -> Int32 = 1;

public func Begin(actor: ref<GameObject>, kind: InteractionKind, source: CName) -> Int32 {
  if IsDefined(actor) {
    let service = WardrobeSystem.Get(actor.GetGame());
    if IsDefined(service) {
      return service.BeginInteraction(actor, kind, source);
    }
  }
  return 0;
}

public func End(game: GameInstance, handle: Int32) {
  let service = WardrobeSystem.Get(game);
  if IsDefined(service) && handle > 0 {
    service.EndInteraction(handle);
  }
}

public func Complete(game: GameInstance, handle: Int32) {
  let service = WardrobeSystem.Get(game);
  if IsDefined(service) && handle > 0 {
    service.CompleteInteraction(handle);
  }
}

