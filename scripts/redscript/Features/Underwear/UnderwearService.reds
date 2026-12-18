module TransmogEX.Features.Underwear

import TransmogEX.Diagnostics.{Info, Trace}
import TransmogEX.Player.{GetPlayerPuppet, NudityPermission, PlayerPuppetRole, ReadNudityPermission}

private struct BlockedPath {
  public let hook: CName;
  public let role: CName;
  public let count: Uint32;
}

private class UnderwearService extends ScriptableService {
  private let gameplayActive: Bool;
  private let gameplayPermission: NudityPermission;
  private let creator: wref<inkCharacterCreationPuppetPreviewGameController>;
  private let creatorActive: Bool;
  private let creatorPermission: NudityPermission;
  private let blocked: array<BlockedPath>;

  public static func Get() -> ref<UnderwearService> {
    let container = GameInstance.GetScriptableServiceContainer();
    if IsDefined(container) {
      return container.GetService(n"TransmogEX.Features.Underwear.UnderwearService") as UnderwearService;
    }
    return null;
  }

  private cb func OnLoad() {
    let callbacks = GameInstance.GetCallbackSystem();
    callbacks
      .RegisterCallback(n"Session/BeforeStart", this, n"OnSessionBeforeStart");
    callbacks.RegisterCallback(n"Session/Ready", this, n"OnSessionReady");
    callbacks
      .RegisterCallback(n"Session/BeforeEnd", this, n"OnSessionBeforeEnd");
  }

  private cb func OnSessionBeforeStart(event: ref<GameSessionEvent>) {
    if event.IsPreGame() {
      return;
    }
    if this.creatorActive {
      this.EndCreator();
    }
    if this.gameplayActive {
      this.FinishScope("gameplay");
    }
    // Sample the game's effective setting before equipment restore can queue default items.
    this.gameplayActive = true;
    this.gameplayPermission = ReadNudityPermission(GetGameInstance());
    Info(
      "Underwear",
      "Gameplay nudity permission " + ToString(this.gameplayPermission)
    );
  }

  private cb func OnSessionReady(event: ref<GameSessionEvent>) {
    if event.IsPreGame() {
      return;
    }
    let game = GetGameInstance();
    if this.AllowsGameplaySuppression() {
      this
        .ClearDefaultAttachments(
          GetPlayerPuppet(game, PlayerPuppetRole.Controllable),
          n"Session/Ready",
          n"Controllable"
        );
    }
  }

  private cb func OnSessionBeforeEnd(event: ref<GameSessionEvent>) {
    if !event.IsPreGame() && this.gameplayActive {
      this.gameplayActive = false;
      this.gameplayPermission = NudityPermission.Unavailable;
      this.FinishScope("gameplay");
    }
  }

  private cb func OnUninitialize() {
    if this.gameplayActive {
      this.FinishScope("gameplay");
    } else if this.creatorActive {
      this.EndCreator();
    }
  }

  public func OpenCreator(controller: ref<inkCharacterCreationPuppetPreviewGameController>) -> Void {
    // A main-menu creator has its own permission snapshot. In-game customization uses the session's snapshot.
    if this.gameplayActive || this.creator == controller {
      return;
    }
    if this.creatorActive {
      this.EndCreator();
    }
    this.creator = controller;
    this.creatorActive = true;
    this.creatorPermission = ReadNudityPermission(GetGameInstance());
    Info(
      "Underwear",
      "Character creation nudity permission " + ToString(this.creatorPermission)
    );
  }

  public func CloseCreator(controller: ref<inkCharacterCreationPuppetPreviewGameController>) -> Void {
    if this.creator == controller {
      this.EndCreator();
    }
  }

  private func EndCreator() -> Void {
    this.creator = null;
    this.creatorActive = false;
    this.creatorPermission = NudityPermission.Unavailable;
    this.FinishScope("character creation");
  }

  public func AllowsGameplaySuppression() -> Bool {
    return this.gameplayActive
      && Equals(this.gameplayPermission, NudityPermission.Allowed);
  }

  public func GameplaySnapshot() -> Int32 =
    this.gameplayActive ? EnumInt(this.gameplayPermission) : 0;

  public func AllowsCreatorSuppression(controller: ref<inkCharacterCreationPuppetPreviewGameController>) -> Bool {
    return this.gameplayActive ? this.AllowsGameplaySuppression() : this.creatorActive
      && this.creator == controller
      && Equals(this.creatorPermission, NudityPermission.Allowed);
  }

  public func GameplayPuppetRole(puppet: wref<gamePuppet>) -> CName {
    if !this.AllowsGameplaySuppression() || !IsDefined(puppet) {
      return n"None";
    }
    let players = GameInstance.GetPlayerSystem(puppet.GetGame());
    if IsDefined(players)
      && (puppet
        == players.GetLocalPlayerMainGameObject()
        || puppet == GetPlayerPuppet(puppet.GetGame(), PlayerPuppetRole.Controllable)) {
      return n"Controllable";
    }
    // Immersive Way spawns this cutscene V record as a separate entity. Match the record if it uses an equipment hook.
    if puppet.GetRecordID() == t"Character.TPP_Player_Cutscene_Female" {
      return n"CutsceneV";
    }
    if puppet == GetPlayerPuppet(puppet.GetGame(), PlayerPuppetRole.Inventory) {
      return n"Inventory";
    }
    if puppet == GetPlayerPuppet(puppet.GetGame(), PlayerPuppetRole.PhotoMode) {
      return n"PhotoMode";
    }
    if puppet == GetPlayerPuppet(puppet.GetGame(), PlayerPuppetRole.Customization) {
      return n"Customization";
    }
    return n"None";
  }

  public func ClearDefaultAttachments(puppet: wref<gamePuppet>, hook: CName, role: CName) -> Void {
    if !IsDefined(puppet) || Equals(role, n"None") {
      return;
    }
    let transactions = GameInstance.GetTransactionSystem(puppet.GetGame());
    if IsDefined(transactions) {
      this
        .ClearDefaultAttachment(transactions, puppet, t"AttachmentSlots.UnderwearTop", hook, role);
      this
        .ClearDefaultAttachment(transactions, puppet, t"AttachmentSlots.UnderwearBottom", hook, role);
    }
  }

  private func ClearDefaultAttachment(
    transactions: ref<TransactionSystem>,
    puppet: wref<gamePuppet>,
    slot: TweakDBID,
    hook: CName,
    role: CName
  ) -> Void {
    // Remove the visual attachment only. A different item in the same slot may be a custom garment.
    let item = transactions.GetItemInSlot(puppet, slot);
    if IsDefined(item)
      && DefaultSlot(item.GetItemID()) == slot
      && transactions.RemoveItemFromSlot(puppet, slot) {
      this.RecordBlocked(hook, role);
    }
  }

  public func RecordBlocked(hook: CName, role: CName) -> Void {
    // Capture the first stack per hook and puppet role. Repeated attempts increment the same counter.
    let index = 0;
    while index < ArraySize(this.blocked) {
      if Equals(this.blocked[index].hook, hook)
        && Equals(this.blocked[index].role, role) {
        this.blocked[index].count += 1u;
        return;
      }
      index += 1;
    }
    let path: BlockedPath;
    path.hook = hook;
    path.role = role;
    path.count = 1u;
    ArrayPush(this.blocked, path);
    Trace(
      "Underwear",
      "Blocked default underwear at "
        + NameToString(hook)
        + " for "
        + NameToString(role)
    );
  }

  private func FinishScope(scope: String) -> Void {
    let total = 0u;
    for path in this.blocked {
      total += path.count;
      Info(
        "Underwear",
        scope
          + " "
          + NameToString(path.role)
          + " "
          + NameToString(path.hook)
          + " blocked "
          + ToString(path.count)
      );
    }
    ArrayClear(this.blocked);
    Info("Underwear", scope + " total blocked " + ToString(total));
  }
}

private func DefaultSlot(item: ItemID) -> TweakDBID {
  let record = ItemID.GetTDBID(item);
  if record == t"Items.Underwear_Basic_01_Top" {
    return t"AttachmentSlots.UnderwearTop";
  }
  if record == t"Items.Underwear_Basic_01_Bottom" {
    return t"AttachmentSlots.UnderwearBottom";
  }
  return TDBID.None();
}

private func BlockGameplay(puppet: wref<gamePuppet>, hook: CName) -> Bool {
  let service = UnderwearService.Get();
  if !IsDefined(service) {
    return false;
  }
  let role = service.GameplayPuppetRole(puppet);
  if Equals(role, n"None") {
    return false;
  }
  service.RecordBlocked(hook, role);
  return true;
}

public func ReadGameplaySnapshot() -> Int32 {
  let service = UnderwearService.Get();
  if !IsDefined(service) {
    return 0;
  }
  return service.GameplaySnapshot();
}

