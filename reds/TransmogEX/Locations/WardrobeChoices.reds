module TransmogEX.Locations

import TransmogEX.Diagnostics.Info

import TransmogEX.Wardrobe.{PresetInfo, WardrobeSystem}

private class ApartmentWardrobeChoices extends ScriptableService {
  private let choices: array<CName>;
  private let displayed: array<CName>;
  private let page: Int32;
  private let board: wref<IBlackboard>;
  private let listener: ref<CallbackHandle>;

  public static func Get() -> ref<ApartmentWardrobeChoices> =
    GameInstance.GetScriptableServiceContainer().GetService(n"TransmogEX.Locations.ApartmentWardrobeChoices") as ApartmentWardrobeChoices;

  private cb func OnLoad() {
    let callbacks = GameInstance.GetCallbackSystem();
    callbacks.RegisterCallback(n"Resource/Loaded", this, n"OnSceneLoaded")
      .AddTarget(ResourceTarget.Path(r"base\\quest\\minor_quests\\mq000\\scenes\\mq000_01_apartment.scene"))
      .AddTarget(ResourceTarget.Path(r"dlc\\dlc6_apart\\loc_dlc6_apart_wat_nid\\quest\\scenes\\dlc6_apart_wat_nid_interactions.scene"))
      .AddTarget(ResourceTarget.Path(r"dlc\\dlc6_apart\\loc_dlc6_apart_wbr_jpn\\quest\\scenes\\dlc6_apart_wbr_jpn_interactions.scene"))
      .AddTarget(ResourceTarget.Path(r"dlc\\dlc6_apart\\loc_dlc6_apart_hey_gle\\quest\\scenes\\dlc6_apart_hey_gle_interactions.scene"))
      .AddTarget(ResourceTarget.Path(r"dlc\\dlc6_apart\\loc_dlc6_apart_cct_dtn\\quest\\scenes\\dlc6_apart_cct_dtn_interactions.scene"));
    callbacks.RegisterCallback(n"Session/BeforeEnd", this, n"OnSessionEnd");
  }

  private static func Tag(slot: Int32) -> TweakDBID =
    TDBID.Create("ChoiceCaptionParts.TXEX_Outfit_" + ToString(slot));

  private static func Fact(slot: Int32) -> String =
    "txex_wardrobe_choice_" + ToString(slot);

  private static func Condition(slot: Int32, original: ref<questIBaseCondition>) -> ref<questIBaseCondition> {
    let check = new questVarComparison_ConditionType();
    check.factName = ApartmentWardrobeChoices.Fact(slot);
    check.comparisonType = EComparisonType.Equal;
    check.value = 1;
    let fact = new questFactsDBCondition();
    fact.type = check;
    if !IsDefined(original) {
      return fact;
    }
    let both = new questLogicalCondition();
    both.operation = questLogicalOperation.AND;
    both.conditions = [original, fact];
    return both;
  }

  private static func WardrobeExit(graph: ref<scnSceneGraph>, choice: ref<scnChoiceNode>,
    out continuation: scnOutputSocket) -> Bool {
    for output in choice.outputSockets {
      if Cast<Uint32>(output.stamp.name) == 0u && Cast<Uint32>(output.stamp.ordinal) == 0u {
        for destination in output.destinations {
          for candidate in graph.graph {
            let node = candidate as scnQuestNode;
            if IsDefined(node) && node.nodeId.id == destination.nodeId.id {
              let ui = node.questNode as questUIManagerNodeDefinition;
              let menu = IsDefined(ui) ? ui.type as questSwitchToScenario_NodeType : null;
              if IsDefined(menu) && Equals(menu.startScenarioName, n"MenuScenario_Wardrobe") {
                for next in node.outputSockets {
                  if Cast<Uint32>(next.stamp.name) == 0u && Cast<Uint32>(next.stamp.ordinal) == 0u
                    && ArraySize(next.destinations) > 0 {
                    continuation = next;
                    return true;
                  }
                }
              }
            }
          }
        }
      }
    }
    return false;
  }

  private cb func OnSceneLoaded(event: ref<ResourceEvent>) {
    let scene = event.GetResource() as scnSceneResource;
    if !IsDefined(scene) || !IsDefined(scene.sceneGraph) {
      return;
    }
    let store = scene.screenplayStore;
    let nextId = 1u;
    for option in store.options {
      if option.itemId.id >= nextId {
        nextId = option.itemId.id + 1u;
      }
    }
    for candidate in scene.sceneGraph.graph {
      let choice = candidate as scnChoiceNode;
      let continuation: scnOutputSocket;
      if IsDefined(choice) && ArraySize(choice.options) == 1
        && ArrayContains(choice.options[0].iconTagIds, t"ChoiceCaptionParts.OpenWardrobeIcon")
        && ApartmentWardrobeChoices.WardrobeExit(scene.sceneGraph, choice, continuation) {
        let template = choice.options[0];
        for speech in store.options {
          if speech.itemId.id == template.screenplayOptionId.id {
            let slot = 0;
            while slot < 9 {
              let tag = ApartmentWardrobeChoices.Tag(slot);
              if !IsDefined(TweakDBInterface.GetChoiceCaptionIconPartRecord(tag)) {
                TweakDBManager.CloneRecord(tag, ApartmentWardrobeChoices.PresetIcon());
              }
              let option = template;
              option.screenplayOptionId.id = nextId;
              option.iconTagIds = [tag];
              option.questCondition = ApartmentWardrobeChoices.Condition(slot, template.questCondition);
              let line = speech;
              line.itemId.id = nextId;
              ArrayPush(store.options, line);
              let socket = continuation;
              socket.stamp.ordinal = Cast<Uint16>(ArraySize(choice.options));
              ArrayInsert(choice.outputSockets, ArraySize(choice.options), socket);
              ArrayPush(choice.options, option);
              nextId += 1u;
              slot += 1;
            }
            break;
          }
        }
      }
    }
    scene.screenplayStore = store;
  }

  public func Refresh(game: GameInstance, names: array<CName>) {
    if !IsDefined(this.listener) {
      let defs = GetAllBlackboardDefs().UIInteractions;
      this.board = GameInstance.GetBlackboardSystem(game).Get(defs);
      if IsDefined(this.board) {
        this.listener = this.board.RegisterListenerVariant(defs.LastAttemptedChoice, this, n"OnChoice");
      }
    }
    this.choices = names;
    let wardrobe = WardrobeSystem.Get(game);
    let nude = wardrobe.ResolvePresetId(n"TXEX.NUDE");
    let showNude = ArrayRemove(this.choices, nude);
    if this.page * 6 >= ArraySize(this.choices) {
      this.page = 0;
    }
    let quests = GameInstance.GetQuestsSystem(game);
    let slot = 0;
    while slot < 9 {
      let enabled = slot == 0 && showNude
        || slot > 0 && slot < 7 && this.page * 6 + slot - 1 < ArraySize(this.choices)
        || slot == 7 && this.page > 0 || slot == 8 && (this.page + 1) * 6 < ArraySize(this.choices);
      let fact = ApartmentWardrobeChoices.Fact(slot);
      let value = enabled ? 1 : 0;
      if quests.GetFactStr(fact) != value {
        quests.SetFactStr(fact, value);
      }
      slot += 1;
    }
  }

  private func Slot(parts: InteractionChoiceCaption) -> Int32 {
    for part in parts.parts {
      let icon = part as InteractionChoiceCaptionIconPart;
      if IsDefined(icon) && IsDefined(icon.iconRecord) {
        let slot = 0;
        while slot < 9 {
          if icon.iconRecord.GetID() == ApartmentWardrobeChoices.Tag(slot) {
            return slot;
          }
          slot += 1;
        }
      }
    }
    return -1;
  }

  public func Render(data: DialogChoiceHubs, game: GameInstance) -> DialogChoiceHubs {
    let wardrobe = WardrobeSystem.Get(game);
    if !IsDefined(wardrobe) {
      return data;
    }
    let hubIndex = 0;
    while hubIndex < ArraySize(data.choiceHubs) {
      let hub = data.choiceHubs[hubIndex];
      let row = 0;
      while row < ArraySize(hub.choices) {
        let choice = hub.choices[row];
        let slot = this.Slot(choice.captionParts);
        if slot >= 0 {
          let index = this.page * 6 + slot - 1;
          let id: CName = n"";
          if slot == 0 {
            id = wardrobe.ResolvePresetId(n"TXEX.NUDE");
            choice.localizedName = "Take off clothes";
          } else {
            if slot == 7 || slot == 8 {
              choice.localizedName = slot == 7 ? "Previous outfits" : "More outfits";
            } else {
              if index < ArraySize(this.choices) {
                id = this.choices[index];
                choice.localizedName = wardrobe.GetPhysicalWardrobeTitle(id);
              }
            }
          }
          ArrayResize(this.displayed, 9);
          this.displayed[slot] = id;
          ChoiceTypeWrapper.ClearType(choice.type, gameinteractionsChoiceType.AlreadyRead);
          hub.choices[row] = choice;
        }
        row += 1;
      }
      data.choiceHubs[hubIndex] = hub;
      hubIndex += 1;
    }
    return data;
  }

  private cb func OnChoice(value: Variant) -> Bool {
    let choice: InteractionAttemptedChoice = FromVariant<InteractionAttemptedChoice>(value);
    if !choice.isSuccess || NotEquals(choice.visualizerType, EVisualizerType.Dialog) {
      return false;
    }
    let slot = this.Slot(choice.choice.captionParts);
    let game = GetGameInstance();
    let wardrobe = WardrobeSystem.Get(game);
    if slot < 0 || !IsDefined(wardrobe) {
      return false;
    }
    if slot < 7 && slot < ArraySize(this.displayed) && NotEquals(this.displayed[slot], n"") {
      let id = this.displayed[slot];
      let equipped = wardrobe.EquipApartmentPreset(id);
      Info("Wardrobe", s"apartment_preset_selection id=\(id) applied=\(equipped)");
    } else {
      if slot == 7 || slot == 8 {
        this.page = Max(0, this.page + (slot == 7 ? -1 : 1));
        this.Refresh(game, wardrobe.ListApartmentPresets());
      }
    }
    return false;
  }

  public func Clear(game: GameInstance) {
    if IsDefined(this.board) && IsDefined(this.listener) {
      let listener = this.listener;
      this.board.UnregisterListenerVariant(GetAllBlackboardDefs().UIInteractions.LastAttemptedChoice, listener);
    }
    this.board = null;
    this.listener = null;
    ArrayClear(this.displayed);
    ArrayClear(this.choices);
    this.page = 0;
    let quests = GameInstance.GetQuestsSystem(game);
    if IsDefined(quests) {
      let slot = 0;
      while slot < 9 {
        let fact = ApartmentWardrobeChoices.Fact(slot);
        if quests.GetFactStr(fact) != 0 {
          quests.SetFactStr(fact, 0);
        }
        slot += 1;
      }
    }
  }

  private cb func OnSessionEnd(event: ref<GameSessionEvent>) {
    this.Clear(GetGameInstance());
  }

  public static func OutfitIcon() -> TweakDBID {
    let clothing = t"ChoiceCaptionParts.ClothesIcon";
    return IsDefined(TweakDBInterface.GetChoiceCaptionIconPartRecord(clothing))
      ? clothing : t"ChoiceCaptionParts.UseIcon";
  }

  public static func PresetIcon() -> TweakDBID {
    let icon = TweakDBInterface.GetUIIconRecord(t"TransmogEX.UIIcon.Preset");
    return IsDefined(icon) && GameInstance.GetResourceDepot().ResourceExists(icon.AtlasResourcePath())
      && IsDefined(TweakDBInterface.GetChoiceCaptionIconPartRecord(t"TransmogEX.ChoiceCaption.Preset"))
      ? t"TransmogEX.ChoiceCaption.Preset" : ApartmentWardrobeChoices.OutfitIcon();
  }

  public static func IsApartmentWardrobe(game: GameInstance, id: EntityID) -> Bool {
    let locations = LocationSystem.Get(game);
    let entity = GameInstance.FindEntityByID(game, id) as GameObject;
    if !IsDefined(locations) || !IsDefined(entity) {
      return false;
    }
    // WardrobeControllerPS can ask for its actions before the Washroom tick
    // has populated the bathroom fixture cache, including after a restore.
    let position = entity.GetWorldPosition();
    for apartment in [n"H10", n"Northside", n"Japantown", n"Glen", n"CorpoPlaza"] {
      let fixture = locations.GetApartmentLocation(apartment, n"Wardrobe");
      if IsDefined(fixture) && Vector4.Distance(position, fixture.position) < 0.75 {
        return true;
      }
    }
    return false;
  }

  public static func EquipQuickPreset(game: GameInstance, id: CName) -> Bool {
    let wardrobe = WardrobeSystem.Get(game);
    let equipped = IsDefined(wardrobe) && wardrobe.EquipApartmentPreset(id);
    Info("Wardrobe", s"apartment_preset_selection id=\(id) applied=\(equipped)");
    return equipped;
  }
}

@wrapMethod(InteractionUIBase)
protected cb func OnDialogsData(value: Variant) -> Bool {
  let player = this.GetPlayerControlledObject();
  if !IsDefined(player) {
    return wrappedMethod(value);
  }
  let data = FromVariant<DialogChoiceHubs>(value);
  let game = player.GetGame();
  let service = ApartmentWardrobeChoices.Get();
  if IsDefined(service) {
    data = service.Render(data, game);
  }
  let devices = LocationPromptHost.Active(game);
  if IsDefined(devices) {
    data = devices.RenderPrompt(data);
  }
  let result = wrappedMethod(ToVariant(data));
  if IsDefined(devices) {
    devices.SyncPromptSelection(data);
  }
  return result;
}

public class TXEX_ApartmentAction extends ActionBool {
  public let kind: Int32;
  public let preset: CName;
  public let page: Int32;

  public func SetupChoice(kind: Int32, label: String, preset: CName, page: Int32) {
    this.kind = kind;
    this.preset = preset;
    this.page = page;
    this.actionName = StringToName("TXEX_Apartment_" + ToString(kind) + "_" + NameToString(preset) + "_" + ToString(page));
    let text = StringToName(label);
    this.prop = DeviceActionPropertyFunctions.SetUpProperty_Bool(this.actionName, true, text, text);
    this.CreateInteraction();
    this.interactionChoice.caption = label;
    InteractionChoiceCaption.Clear(this.interactionChoice.captionParts);
    InteractionChoiceCaption.AddTextPart(this.interactionChoice.captionParts, label);
    let icon = TweakDBInterface.GetChoiceCaptionIconPartRecord(kind == 4 ? ApartmentWardrobeChoices.PresetIcon() : ApartmentWardrobeChoices.OutfitIcon());
    if IsDefined(icon) {
      InteractionChoiceCaption.AddPartFromRecord(this.interactionChoice.captionParts, icon);
    }
  }
}

@addField(WardrobeControllerPS)
private let txexQuickPage: Int32;

@addMethod(WardrobeControllerPS)
private func TXEX_AppendChoice(out actions: array<ref<DeviceAction>>, player: ref<PlayerPuppet>,
    kind: Int32, label: String, id: CName, page: Int32) {
  let action = new TXEX_ApartmentAction();
  action.clearanceLevel = 2;
  action.SetUp(this);
  action.SetExecutor(player);
  action.SetupChoice(kind, label, id, page);
  ArrayPush(actions, action);
}

@wrapMethod(WardrobeControllerPS)
public func GetActions(out actions: array<ref<DeviceAction>>, context: GetActionsContext) -> Bool {
  let id = PersistentID.ExtractEntityID(this.GetID());
  let baseResult = wrappedMethod(actions, context);
  let game = this.GetGameInstance();
  let player = GetPlayer(game);
  let devices = LocationPromptHost.GetDefault(game);
  if !IsDefined(player) || !IsDefined(devices) || context.processInitiatorObject != player
    || NotEquals(context.requestType, gamedeviceRequestType.Direct) || player.IsDead() || player.IsInCombat() {
    return baseResult;
  }
  let nativeWardrobe = false;
  for action in actions {
    if IsDefined(action as OpenWardrobeUI) {
      nativeWardrobe = true;
    }
  }
  if !nativeWardrobe || !ApartmentWardrobeChoices.IsApartmentWardrobe(game, id) {
    return baseResult;
  }
  let wardrobe = WardrobeSystem.Get(game);
  let names = devices.QuickPresets();
  if !IsDefined(wardrobe) || ArraySize(names) == 0 {
    return baseResult;
  }
  let nude = wardrobe.ResolvePresetId(n"TXEX.NUDE");
  if ArrayRemove(names, nude) {
    this.TXEX_AppendChoice(actions, player, 4, wardrobe.GetPhysicalWardrobeTitle(nude), nude, 0);
  }
  if this.txexQuickPage * 6 >= ArraySize(names) {
    this.txexQuickPage = 0;
  }
  let index = this.txexQuickPage * 6;
  let stop = index + 6;
  while index < stop && index < ArraySize(names) {
    let preset = names[index];
    this.TXEX_AppendChoice(actions, player, 4, wardrobe.GetPhysicalWardrobeTitle(preset), preset, 0);
    index += 1;
  }
  if this.txexQuickPage > 0 {
    this.TXEX_AppendChoice(actions, player, 5, "Previous outfits", n"", this.txexQuickPage - 1);
  }
  if index < ArraySize(names) {
    this.TXEX_AppendChoice(actions, player, 5, "More outfits", n"", this.txexQuickPage + 1);
  }
  return true;
}

@addMethod(WardrobeControllerPS)
public func OnTXEX_ApartmentAction(event: ref<TXEX_ApartmentAction>) -> EntityNotificationType {
  let game = this.GetGameInstance();
  let player = GetPlayer(game);
  let id = PersistentID.ExtractEntityID(this.GetID());
  let devices = LocationPromptHost.GetDefault(game);
  if !IsDefined(player) || !IsDefined(devices) || event.GetExecutor() != player || player.IsDead() || player.IsInCombat() {
    return EntityNotificationType.DoNotNotifyEntity;
  }
  if ApartmentWardrobeChoices.IsApartmentWardrobe(game, id) {
    if event.kind == 4 {
      ApartmentWardrobeChoices.EquipQuickPreset(game, event.preset);
    } else {
      if event.kind == 5 {
        this.txexQuickPage = event.page;
      }
    }
  }
  this.UseNotifier(event);
  return EntityNotificationType.DoNotNotifyEntity;
}
