module TransmogEX.Features.Wardrobe

import TransmogEX.Wardrobe.WardrobeSystem

@wrapMethod(SaveGameMenuGameController)
protected cb func OnSavingComplete(success: Bool, locks: array<gameSaveLock>) -> Bool {
  let manualSave = this.m_saveInProgress;
  let result = wrappedMethod(success, locks);
  if manualSave {
    let service = WardrobeSystem.Get(GetGameInstance());
    if IsDefined(service) {
      service.ConfirmPreparedManualSave(success);
    }
  }
  return result;
}

