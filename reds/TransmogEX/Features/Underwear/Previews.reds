module TransmogEX.Features.Underwear

// The main-menu creator can open outside a gameplay session. Capture its permission before preview setup.
@wrapMethod(inkCharacterCreationPuppetPreviewGameController)
protected cb func OnInitialize() -> Bool {
  let service = UnderwearService.Get();
  if IsDefined(service) {
    service.OpenCreator(this);
  }
  return wrappedMethod();
}

@wrapMethod(inkCharacterCreationPuppetPreviewGameController)
protected cb func OnUninitialize() -> Bool {
  let service = UnderwearService.Get();
  if IsDefined(service) {
    service.CloseCreator(this);
  }
  return wrappedMethod();
}

// Operate on each controller's preview puppet after initialization. The player may have their own attachment.
@wrapMethod(inkPuppetPreviewGameController)
protected cb func OnPreviewInitialized() -> Bool {
  let result = wrappedMethod();
  let service = UnderwearService.Get();
  if !IsDefined(service) {
    return result;
  }
  let creator = this as inkCharacterCreationPuppetPreviewGameController;
  if IsDefined(creator) && service.AllowsCreatorSuppression(creator) {
    service
      .ClearDefaultAttachments(this.GetGamePuppet(), n"OnPreviewInitialized", n"Customization");
  } else if IsDefined(this as inkInventoryPuppetPreviewGameController) {
    ClearInventoryPreview(this.GetGamePuppet(), n"OnPreviewInitialized");
  }
  return result;
}

// Garment and wardrobe controllers can dress the preview after the base callback returns.
@wrapMethod(GarmentItemPreviewGameController)
protected cb func OnPreviewInitialized() -> Bool {
  let result = wrappedMethod();
  ClearInventoryPreview(this.GetGamePuppet(), n"GarmentItemPreviewGameController.OnPreviewInitialized");
  return result;
}

@wrapMethod(WardrobeSetPreviewGameController)
protected cb func OnPreviewInitialized() -> Bool {
  let result = wrappedMethod();
  ClearInventoryPreview(this.GetGamePuppet(), n"WardrobeSetPreviewGameController.OnPreviewInitialized");
  return result;
}

// Returning from an outfit preview copies V's equipment back onto the same preview puppet.
@wrapMethod(WardrobeSetPreviewGameController)
public final func RestorePuppetEquipment() {
  wrappedMethod();
  ClearInventoryPreview(this.GetGamePuppet(), n"RestorePuppetEquipment");
}

@wrapMethod(WardrobeSetPreviewGameController)
public final func SyncUnderwearToEquipmentSystem() {
  let service = UnderwearService.Get();
  if IsDefined(service) && service.AllowsGameplaySuppression() {
    // Vanilla sync only manages these two slots. Clear matching visuals without copying the defaults.
    service.RecordBlocked(n"SyncUnderwearToEquipmentSystem", n"Inventory");
    service
      .ClearDefaultAttachments(
        this.GetGamePuppet(),
        n"SyncUnderwearToEquipmentSystem.Cleanup",
        n"Inventory"
      );
    return;
  }
  wrappedMethod();
}

// Photo Mode constructs its own puppet and copies visible items from V. Filter the copy sourced from main V.
@wrapMethod(PhotoModePlayerEntityComponent)
private final func PutOnFakeItem(itemToAdd: ItemID, puppet: wref<PlayerPuppet>, isLeftHandWeapon: Bool) {
  if TDBID.IsValid(DefaultSlot(itemToAdd)) {
    let service = UnderwearService.Get();
    if IsDefined(service)
      && service.AllowsGameplaySuppression()
      && this.customizable
      && this.mainPuppet == puppet {
      service
        .RecordBlocked(n"PhotoModePlayerEntityComponent.PutOnFakeItem", n"PhotoMode");
      return;
    }
  }
  wrappedMethod(itemToAdd, puppet, isLeftHandWeapon);
}

// SetupInventory establishes fakePuppet. Clear an exact default attachment already present on that preview.
@wrapMethod(PhotoModePlayerEntityComponent)
private final func SetupInventory(isCurrentPlayerObjectCustomizable: Bool) {
  wrappedMethod(isCurrentPlayerObjectCustomizable);
  let service = UnderwearService.Get();
  if isCurrentPlayerObjectCustomizable
    && IsDefined(service)
    && service.AllowsGameplaySuppression() {
    service
      .ClearDefaultAttachments(
        this.fakePuppet,
        n"PhotoModePlayerEntityComponent.SetupInventory",
        n"PhotoMode"
      );
  }
}

private func ClearInventoryPreview(puppet: wref<gamePuppet>, hook: CName) -> Void {
  let service = UnderwearService.Get();
  if IsDefined(service) && service.AllowsGameplaySuppression() {
    service.ClearDefaultAttachments(puppet, hook, n"Inventory");
  }
}

