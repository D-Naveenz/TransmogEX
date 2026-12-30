module EquipmentEx

// EquipmentEx 1.3.3
// TransmogEX compatibility replacement. See LICENSE for upstream attribution.
import TransmogEX.Diagnostics.Info
import TransmogEX.EquipmentExOverrides.ApplyAvailableOutfitParts
import TransmogEX.Wardrobe.{CanMutatePreset, DrawEquipmentPresetRow, IsOpeningPhysicalWardrobe, IsReservedPreset, PresetCatalogSink, SavedPreset, SavedPresetPart, TakeManagedEditRequest}
import TransmogEX.Features.Wardrobe.{WardrobeEditControls, WardrobePanelUpdate, WardrobePresetPanel}
import Codeware.UI.*

public abstract class CompatibilityManager {
  public static func RequiredCodeware() -> String = "1.21.4";

  public static func RequiredArchiveXL() -> String = "1.28.12";

  public static func RequiredTweakXL() -> String = "1.12.2";

  public static func CheckRequirements() -> Bool {
    return Codeware.Require(CompatibilityManager.RequiredCodeware())
      && ArchiveXL.Require(CompatibilityManager.RequiredArchiveXL())
      && TweakXL.Require(CompatibilityManager.RequiredTweakXL());
  }

  public static func CheckConflicts(game: GameInstance, out conflicts: array<String>) -> Bool {
    if IsDefined(GameInstance
      .GetScriptableSystemsContainer(game)
      .Get(n"WardrobeSystemExtra")) {
      ArrayPush(conflicts, "Wardrobe Extras");
    }
    let dataManager = new InventoryDataManagerV2();
    dataManager.Initialize(GetPlayer(game));
    let questsSystem = GameInstance.GetQuestsSystem(game);
    let transmogEnabled = questsSystem.GetFact(n"transmog_enabled");
    questsSystem.SetFact(n"transmog_enabled", 7);
    if dataManager.IsTransmogEnabled() != 7 {
      ArrayPush(conflicts, "True Hidden Everything");
    }
    questsSystem.SetFact(n"transmog_enabled", transmogEnabled);
    let itemController = new InventoryItemDisplayController();
    itemController.SetLocked(true, true);
    if !itemController.m_isLocked {
      if itemController.m_visibleWhenLocked {
        ArrayPush(conflicts, "No Special Outfit Lock");
      } else {
        ArrayPush(conflicts, "Never Lock Outfits");
      }
    }
    if GameFileExists("archive/pc/mod/basegame_underwear_patch.archive") {
      ArrayPush(conflicts, "Underwear Remover by Sorrow446");
    }
    return ArraySize(conflicts) == 0;
  }

  public static func CheckConflicts(game: GameInstance) -> Bool {
    let conflicts: array<String>;
    return CompatibilityManager.CheckConflicts(game, conflicts);
  }

  public static func IsUserNotified() -> Bool {
    return TweakDBInterface.GetBool(t"EquipmentEx.isUserNotified", false);
  }

  public static func MarkAsNotified() {
    TweakDBManager.SetFlat(t"EquipmentEx.isUserNotified", true);
  }
}

@if(ModuleExists("EquipmentEx.DevMode"))
public func DevMode() -> Bool = true;

@if(!ModuleExists("EquipmentEx.DevMode"))
public func DevMode() -> Bool = false;

public class InventoryHelper extends ScriptableSystem {
  private let m_player: wref<GameObject>;
  private let m_transactionSystem: wref<TransactionSystem>;
  private let m_wardrobeSystem: wref<WardrobeSystem>;
  private let m_inventoryManager: wref<InventoryDataManagerV2>;
  private let m_stash: wref<Stash>;

  private func OnPlayerAttach(request: ref<PlayerAttachRequest>) {
    this.m_player = GameInstance
      .GetPlayerSystem(this.GetGameInstance())
      .GetLocalPlayerMainGameObject();
    this.m_transactionSystem = GameInstance.GetTransactionSystem(this.GetGameInstance());
    this.m_wardrobeSystem = GameInstance.GetWardrobeSystem(this.GetGameInstance());
    this.m_inventoryManager = EquipmentSystem.GetData(this.m_player).GetInventoryManager();
  }

  private func IsValidItem(itemID: ItemID) -> Bool {
    let itemRecordId = ItemID.GetTDBID(itemID);
    let itemRecord = TweakDBInterface.GetClothingRecord(itemRecordId);
    return IsDefined(itemRecord);
  }

  public func GetStash() -> wref<Stash> {
    return this.m_stash;
  }

  public func AddStash(stash: ref<Stash>) {
    if !IsDefined(this.m_stash) {
      this.m_stash = stash;
    }
  }

  public func GetStashItems(out items: array<InventoryItemData>) {
    let stashItems: array<wref<gameItemData>>;
    this.m_transactionSystem.GetItemList(this.m_stash, stashItems);
    for itemData in stashItems {
      if this.IsValidItem(itemData.GetID()) {
        ArrayPush(items, this.m_inventoryManager.GetCachedInventoryItemData(itemData));
      }
    }
  }

  public func GetPlayerItems(out items: array<InventoryItemData>, opt excludes: array<ItemModParams>) {
    for itemData in this.m_inventoryManager.GetPlayerInventoryData() {
      let itemID = itemData.ID;
      if this.IsValidItem(itemID) {
        let diff = 0;
        for exclude in excludes {
          if Equals(exclude.itemID, itemID) {
            diff += exclude.quantity;
          }
        }
        if itemData.Quantity - diff > 0 {
          ArrayPush(items, itemData);
        }
      }
    }
  }

  public func GetWardrobeItems(out items: array<InventoryItemData>) {
    for itemID in this.m_wardrobeSystem.GetStoredItemIDs() {
      if this.IsValidItem(itemID) {
        ArrayPush(items, this.m_inventoryManager.GetInventoryItemDataFromItemID(itemID));
      }
    }
  }

  public func GetAvailableItems(opt excludes: array<ItemModParams>) -> array<InventoryItemData> {
    let items: array<InventoryItemData>;
    switch ViewManager.GetInstance(this.GetGameInstance()).GetItemSource() {
      case WardrobeItemSource.InventoryOnly:
        this.GetPlayerItems(items, excludes);
        break;
      case WardrobeItemSource.InventoryAndStash:
        this.GetPlayerItems(items, excludes);
        this.GetStashItems(items);
        break;
      case WardrobeItemSource.WardrobeStore:
        this.GetWardrobeItems(items);
        break;
    }
    return items;
  }

  public func DiscardItem(itemID: ItemID) {
    switch ViewManager.GetInstance(this.GetGameInstance()).GetItemSource() {
      case WardrobeItemSource.InventoryOnly:
        this.m_transactionSystem.RemoveItem(this.m_player, itemID, 1);
        break;
      case WardrobeItemSource.InventoryAndStash:
        this.m_transactionSystem.RemoveItem(this.m_player, itemID, 1);
        this.m_transactionSystem.RemoveItem(this.m_stash, itemID, 1);
        break;
      case WardrobeItemSource.WardrobeStore:
        this.m_wardrobeSystem.ForgetItemID(itemID);
        break;
    }
  }

  public static func GetInstance(game: GameInstance) -> ref<InventoryHelper> {
    return GameInstance
      .GetScriptableSystemsContainer(game)
      .Get(NameOf<InventoryHelper>()) as InventoryHelper;
  }
}

struct ExtractedSet {
  public let setID: Int32;
  public let clothingList: array<SSlotVisualInfo>;
}

@if(!ModuleExists("ExtraWardrobeSlots.Utils"))
func ExtractClothingSets(game: GameInstance) -> array<ExtractedSet> {
  let wardrobeSystem = GameInstance.GetWardrobeSystem(game);
  let clothingSets = wardrobeSystem.GetClothingSets();
  let extractedSets: array<ExtractedSet>;
  for clothingSet in clothingSets {
    if ArraySize(clothingSet.clothingList) > 0 {
      ArrayPush(
        extractedSets,
        ExtractedSet(EnumInt(clothingSet.setID) + 1, clothingSet.clothingList)
      );
    }
  }
  return extractedSets;
}

@if(ModuleExists("ExtraWardrobeSlots.Utils"))
func ExtractClothingSets(game: GameInstance) -> array<ExtractedSet> {
  let wardrobeSystem = WardrobeSystemExtra.GetInstance(game);
  let clothingSets = wardrobeSystem.GetClothingSets();
  let extractedSets: array<ExtractedSet>;
  for clothingSet in clothingSets {
    if ArraySize(clothingSet.clothingList) > 0 {
      ArrayPush(
        extractedSets,
        new ExtractedSet(EnumInt(clothingSet.setID) + 1, clothingSet.clothingList)
      );
    }
  }
  return extractedSets;
}

struct BaseSlotConfig {
  public let slotID: TweakDBID;
  public let equipmentArea: gamedataEquipmentArea;

  public static func Create(slotID: TweakDBID, equipmentArea: gamedataEquipmentArea) -> BaseSlotConfig {
    return BaseSlotConfig(slotID, equipmentArea);
  }
}

struct ExtraSlotConfig {
  public let slotID: TweakDBID;
  public let slotName: CName;
  public let slotArea: CName;
  public let garmentOffset: Int32;
  public let relatedSlotIDs: array<TweakDBID>;
  public let dependencySlotIDs: array<TweakDBID>;
  public let displayName: String;

  public static func Create(
    slotArea: CName,
    slotName: CName,
    garmentOffset: Int32,
    opt relatedIDs: array<TweakDBID>,
    opt dependencyIDs: array<TweakDBID>
  ) -> ExtraSlotConfig {
    return ExtraSlotConfig(
      TDBID.Create(NameToString(slotName)),
      slotName,
      slotArea,
      garmentOffset,
      relatedIDs,
      dependencyIDs,
      "Gameplay-" + StrReplace(NameToString(slotName), ".", "-")
    );
  }
}

public abstract class OutfitConfig {
  public static func BaseSlots() -> array<BaseSlotConfig> = [
    BaseSlotConfig.Create(t"AttachmentSlots.Head", gamedataEquipmentArea.Head),
    BaseSlotConfig.Create(t"AttachmentSlots.Eyes", gamedataEquipmentArea.Face),
    BaseSlotConfig
      .Create(t"AttachmentSlots.Chest", gamedataEquipmentArea.InnerChest),
    BaseSlotConfig
      .Create(t"AttachmentSlots.Torso", gamedataEquipmentArea.OuterChest),
    BaseSlotConfig.Create(t"AttachmentSlots.Legs", gamedataEquipmentArea.Legs),
    BaseSlotConfig.Create(t"AttachmentSlots.Feet", gamedataEquipmentArea.Feet),
    BaseSlotConfig
      .Create(t"AttachmentSlots.UnderwearTop", gamedataEquipmentArea.UnderwearTop),
    BaseSlotConfig
      .Create(t"AttachmentSlots.UnderwearBottom", gamedataEquipmentArea.UnderwearBottom)
  ];

  public static func OutfitSlots() -> array<ExtraSlotConfig> = [
    ExtraSlotConfig
      .Create(n"Head", n"OutfitSlots.Head", 310000, [t"AttachmentSlots.Head"]),
    ExtraSlotConfig
      .Create(n"Head", n"OutfitSlots.Balaclava", 160000, [t"AttachmentSlots.Head"]),
    ExtraSlotConfig
      .Create(n"Face", n"OutfitSlots.Mask", 170000, [t"AttachmentSlots.Eyes"]),
    ExtraSlotConfig
      .Create(n"Face", n"OutfitSlots.Glasses", 190000, [t"AttachmentSlots.Eyes"]),
    ExtraSlotConfig
      .Create(n"Face", n"OutfitSlots.Eyes", 130000, [t"AttachmentSlots.Eyes"]),
    ExtraSlotConfig
      .Create(n"Face", n"OutfitSlots.EyeLeft", 140000, [t"AttachmentSlots.Eyes"]),
    ExtraSlotConfig
      .Create(n"Face", n"OutfitSlots.EyeRight", 140000, [t"AttachmentSlots.Eyes"]),
    ExtraSlotConfig
      .Create(n"Face", n"OutfitSlots.Wreath", 180000, [t"AttachmentSlots.Eyes"]),
    ExtraSlotConfig
      .Create(n"Ears", n"OutfitSlots.EarLeft", 140000, [], [t"AttachmentSlots.Head"]),
    ExtraSlotConfig
      .Create(n"Ears", n"OutfitSlots.EarRight", 140000, [], [t"AttachmentSlots.Head"]),
    ExtraSlotConfig
      .Create(n"Neck", n"OutfitSlots.Neckwear", 200000, [], [t"AttachmentSlots.Head"]),
    ExtraSlotConfig
      .Create(n"Neck", n"OutfitSlots.NecklaceTight", 190000, [], [t"AttachmentSlots.Head"]),
    ExtraSlotConfig.Create(n"Neck", n"OutfitSlots.NecklaceShort", 190000),
    ExtraSlotConfig.Create(n"Neck", n"OutfitSlots.NecklaceLong", 190000),
    ExtraSlotConfig
      .Create(
        n"Torso",
        n"OutfitSlots.TorsoUnder",
        120000,
        [t"AttachmentSlots.Chest"],
        [
          t"AttachmentSlots.Head",
          t"AttachmentSlots.Torso",
          t"AttachmentSlots.Hands"
        ]
      ),
    ExtraSlotConfig
      .Create(
        n"Torso",
        n"OutfitSlots.TorsoInner",
        150000,
        [t"AttachmentSlots.Chest"],
        [
          t"AttachmentSlots.Head",
          t"AttachmentSlots.Torso",
          t"AttachmentSlots.Hands"
        ]
      ),
    ExtraSlotConfig
      .Create(
        n"Torso",
        n"OutfitSlots.TorsoMiddle",
        180000,
        [t"AttachmentSlots.Torso"],
        [t"AttachmentSlots.Head", t"AttachmentSlots.Hands"]
      ),
    ExtraSlotConfig
      .Create(
        n"Torso",
        n"OutfitSlots.TorsoOuter",
        210000,
        [t"AttachmentSlots.Torso"],
        [t"AttachmentSlots.Head", t"AttachmentSlots.Hands"]
      ),
    ExtraSlotConfig
      .Create(
        n"Torso",
        n"OutfitSlots.TorsoAux",
        240000,
        [t"AttachmentSlots.Torso"],
        [t"AttachmentSlots.Head", t"AttachmentSlots.Hands"]
      ),
    ExtraSlotConfig.Create(n"Back", n"OutfitSlots.Back", 220000),
    ExtraSlotConfig.Create(n"Waist", n"OutfitSlots.Waist", 200000),
    ExtraSlotConfig.Create(n"Arms", n"OutfitSlots.ShoulderLeft", 200000),
    ExtraSlotConfig.Create(n"Arms", n"OutfitSlots.ShoulderRight", 200000),
    ExtraSlotConfig.Create(n"Arms", n"OutfitSlots.ElbowLeft", 200000),
    ExtraSlotConfig.Create(n"Arms", n"OutfitSlots.ElbowRight", 200000),
    ExtraSlotConfig
      .Create(n"Arms", n"OutfitSlots.WristLeft", 160000, [], [t"AttachmentSlots.Hands"]),
    ExtraSlotConfig
      .Create(n"Arms", n"OutfitSlots.WristRight", 160000, [], [t"AttachmentSlots.Hands"]),
    ExtraSlotConfig
      .Create(n"Hands", n"OutfitSlots.Hands", 160000, [], [t"AttachmentSlots.Hands"]),
    ExtraSlotConfig
      .Create(n"Hands", n"OutfitSlots.HandLeft", 170000, [], [t"AttachmentSlots.Hands"]),
    ExtraSlotConfig
      .Create(n"Hands", n"OutfitSlots.HandRight", 170000, [], [t"AttachmentSlots.Hands"]),
    ExtraSlotConfig
      .Create(
        n"Hands",
        n"OutfitSlots.HandPropLeft",
        310000,
        [],
        [t"AttachmentSlots.Hands"]
      ),
    ExtraSlotConfig
      .Create(
        n"Hands",
        n"OutfitSlots.HandPropRight",
        310000,
        [],
        [t"AttachmentSlots.Hands"]
      ),
    ExtraSlotConfig
      .Create(
        n"Fingers",
        n"OutfitSlots.FingersLeft",
        180000,
        [],
        [t"AttachmentSlots.Hands"]
      ),
    ExtraSlotConfig
      .Create(
        n"Fingers",
        n"OutfitSlots.FingersRight",
        180000,
        [],
        [t"AttachmentSlots.Hands"]
      ),
    ExtraSlotConfig
      .Create(
        n"Fingers",
        n"OutfitSlots.FingernailsLeft",
        100000,
        [],
        [t"AttachmentSlots.Hands"]
      ),
    ExtraSlotConfig
      .Create(
        n"Fingers",
        n"OutfitSlots.FingernailsRight",
        100000,
        [],
        [t"AttachmentSlots.Hands"]
      ),
    ExtraSlotConfig
      .Create(
        n"Legs",
        n"OutfitSlots.LegsInner",
        130000,
        [t"AttachmentSlots.Legs"],
        [t"AttachmentSlots.Feet"]
      ),
    ExtraSlotConfig
      .Create(
        n"Legs",
        n"OutfitSlots.LegsMiddle",
        160000,
        [t"AttachmentSlots.Legs"],
        [t"AttachmentSlots.Feet"]
      ),
    ExtraSlotConfig
      .Create(
        n"Legs",
        n"OutfitSlots.LegsOuter",
        190000,
        [t"AttachmentSlots.Legs"],
        [t"AttachmentSlots.Feet"]
      ),
    ExtraSlotConfig
      .Create(n"Legs", n"OutfitSlots.ThighLeft", 140000, [], [t"AttachmentSlots.Feet"]),
    ExtraSlotConfig
      .Create(n"Legs", n"OutfitSlots.ThighRight", 140000, [], [t"AttachmentSlots.Feet"]),
    ExtraSlotConfig
      .Create(n"Legs", n"OutfitSlots.KneeLeft", 140000, [], [t"AttachmentSlots.Feet"]),
    ExtraSlotConfig
      .Create(n"Legs", n"OutfitSlots.KneeRight", 140000, [], [t"AttachmentSlots.Feet"]),
    ExtraSlotConfig
      .Create(n"Legs", n"OutfitSlots.AnkleLeft", 140000, [], [t"AttachmentSlots.Feet"]),
    ExtraSlotConfig
      .Create(n"Legs", n"OutfitSlots.AnkleRight", 140000, [], [t"AttachmentSlots.Feet"]),
    ExtraSlotConfig
      .Create(n"Feet", n"OutfitSlots.Feet", 180000, [t"AttachmentSlots.Feet"]),
    ExtraSlotConfig
      .Create(n"Toes", n"OutfitSlots.ToesLeft", 120000, [], [t"AttachmentSlots.Feet"]),
    ExtraSlotConfig
      .Create(n"Toes", n"OutfitSlots.ToesRight", 120000, [], [t"AttachmentSlots.Feet"]),
    ExtraSlotConfig
      .Create(n"Toes", n"OutfitSlots.ToenailsLeft", 100000, [], [t"AttachmentSlots.Feet"]),
    ExtraSlotConfig
      .Create(n"Toes", n"OutfitSlots.ToenailsRight", 100000, [], [t"AttachmentSlots.Feet"]),
    ExtraSlotConfig
      .Create(
        n"Body",
        n"OutfitSlots.BodyUnder",
        110000,
        [t"AttachmentSlots.Chest", t"AttachmentSlots.Legs"],
        [
          t"AttachmentSlots.Head",
          t"AttachmentSlots.Torso",
          t"AttachmentSlots.Feet",
          t"AttachmentSlots.Hands"
        ]
      ),
    ExtraSlotConfig
      .Create(
        n"Body",
        n"OutfitSlots.BodyInner",
        140000,
        [t"AttachmentSlots.Chest", t"AttachmentSlots.Legs"],
        [
          t"AttachmentSlots.Head",
          t"AttachmentSlots.Torso",
          t"AttachmentSlots.Feet",
          t"AttachmentSlots.Hands"
        ]
      ),
    ExtraSlotConfig
      .Create(
        n"Body",
        n"OutfitSlots.BodyMiddle",
        170000,
        [t"AttachmentSlots.Torso", t"AttachmentSlots.Legs"],
        [
          t"AttachmentSlots.Head",
          t"AttachmentSlots.Torso",
          t"AttachmentSlots.Feet",
          t"AttachmentSlots.Hands"
        ]
      ),
    ExtraSlotConfig
      .Create(
        n"Body",
        n"OutfitSlots.BodyOuter",
        300000,
        [t"AttachmentSlots.Torso", t"AttachmentSlots.Legs"],
        [
          t"AttachmentSlots.Head",
          t"AttachmentSlots.Torso",
          t"AttachmentSlots.Feet",
          t"AttachmentSlots.Hands"
        ]
      )
  ];
}

public class OutfitUpdated extends Event {
  public let isActive: Bool;
  public let outfitName: CName;
}

public class OutfitPartUpdated extends Event {
  public let itemID: ItemID;
  public let itemName: String;
  public let slotID: TweakDBID;
  public let slotName: String;
  public let isEquipped: Bool;
}

public class OutfitMappingUpdated extends Event {
}

public class OutfitListUpdated extends Event {
}

public class OutfitPart {
  private persistent let m_itemID: ItemID;
  private persistent let m_slotID: TweakDBID;

  public func GetItemID() -> ItemID {
    return this.m_itemID;
  }

  public func GetItemHash() -> Uint64 {
    return ItemID.GetCombinedHash(this.m_itemID);
  }

  public func SetItemID(itemID: ItemID) {
    this.m_itemID = itemID;
  }

  public func GetSlotID() -> TweakDBID {
    return this.m_slotID;
  }

  public func SetSlotID(slotID: TweakDBID) {
    this.m_slotID = slotID;
  }

  public static func Create(itemID: ItemID, slotID: TweakDBID) -> ref<OutfitPart> {
    let instance = new OutfitPart();
    instance.m_itemID = itemID;
    instance.m_slotID = slotID;
    return instance;
  }

  public static func Clone(source: ref<OutfitPart>) -> ref<OutfitPart> {
    return OutfitPart.Create(source.m_itemID, source.m_slotID);
  }
}

public class TXEX_StockOutfit {
  public let name: CName;
  public let timestamp: Float;
  public let parts: array<ref<OutfitPart>>;

  private static func CopyParts(source: array<ref<OutfitPart>>) -> array<ref<OutfitPart>> {
    let result: array<ref<OutfitPart>>;
    for part in source {
      ArrayPush(result, IsDefined(part) ? OutfitPart.Clone(part) : null);
    }
    return result;
  }

  public static func Capture(name: CName, timestamp: Float, parts: array<ref<OutfitPart>>) -> ref<TXEX_StockOutfit> {
    let result = new TXEX_StockOutfit();
    result.name = name;
    result.timestamp = timestamp;
    result.parts = TXEX_StockOutfit.CopyParts(parts);
    return result;
  }

  public static func SameParts(left: array<ref<OutfitPart>>, right: array<ref<OutfitPart>>) -> Bool {
    if ArraySize(left) != ArraySize(right) {
      return false;
    }
    let index = 0;
    while index < ArraySize(left) {
      if NotEquals(IsDefined(left[index]), IsDefined(right[index]))
        || IsDefined(left[index]) && (NotEquals(left[index].GetItemID(), right[index].GetItemID())
          || NotEquals(left[index].GetSlotID(), right[index].GetSlotID())) {
        return false;
      }
      index += 1;
    }
    return true;
  }

  public func HasValidParts() -> Bool {
    for part in this.parts {
      if !IsDefined(part)
        || !ItemID.IsValid(part.GetItemID())
        || !TDBID.IsValid(part.GetSlotID()) {
        return false;
      }
    }
    return true;
  }
}

public class TXEX_StockCatalog {
  public let outfits: array<ref<TXEX_StockOutfit>>;
  public let importedVanilla: Bool;
  public let active: Bool;
  public let activeMatchesPreset: Bool;
  public let activeOutfit: ref<TXEX_StockOutfit>;
}

class OutfitSet {
  public func TXEX_GetTimestamp() -> Float = this.m_timestamp;

  public static func TXEX_FromCatalog(incoming: ref<TXEX_StockOutfit>) -> ref<OutfitSet> {
    let outfit = new OutfitSet();
    outfit.m_name = incoming.name;
    outfit.m_timestamp = incoming.timestamp;
    for part in incoming.parts {
      ArrayPush(outfit.m_parts, OutfitPart.Clone(part));
    }
    outfit.UpdateHash();
    return outfit;
  }

  private persistent let m_name: CName;
  private persistent let m_parts: array<ref<OutfitPart>>;
  private persistent let m_timestamp: Float;
  private let m_hash: Uint64;

  public func GetName() -> CName {
    return this.m_name;
  }

  public func SetName(name: CName) {
    if !IsReservedPreset(this.m_name) && !IsReservedPreset(name) {
      this.m_name = name;
    }
  }

  public func GetParts() -> array<ref<OutfitPart>> {
    if !IsReservedPreset(this.m_name) {
      return this.m_parts;
    }
    let copies: array<ref<OutfitPart>>;
    for part in this.m_parts {
      ArrayPush(copies, OutfitPart.Clone(part));
    }
    return copies;
  }

  public func SetParts(parts: array<ref<OutfitPart>>) {
    if CanMutatePreset(this.m_name, true) {
      this.AssignParts(parts);
    }
  }

  private func AssignParts(parts: array<ref<OutfitPart>>) {
    ArrayResize(this.m_parts, ArraySize(parts));
    let i = 0;
    for part in parts {
      this.m_parts[i] = OutfitPart.Clone(part);
      i += 1;
    }
    this.UpdateHash();
  }

  public func GetHash() -> Uint64 {
    return this.m_hash;
  }

  public func UpdateHash() {
    this.m_hash = OutfitSet.MakeHash(this.m_parts);
  }

  public static func Create(name: CName, timestamp: Float, parts: array<ref<OutfitPart>>) -> ref<OutfitSet> {
    let instance = new OutfitSet();
    instance.m_name = name;
    instance.m_timestamp = timestamp;
    instance.AssignParts(parts);
    return instance;
  }

  public static func Clone(name: CName, timestamp: Float, source: ref<OutfitSet>) -> ref<OutfitSet> {
    return OutfitSet.Create(name, timestamp, source.m_parts);
  }

  public static func MakeHash(parts: array<ref<OutfitPart>>) -> Uint64 {
    if ArraySize(parts) == 0 {
      return 0ul;
    }
    let items: array<Uint64>;
    for part in parts {
      if IsDefined(part) {
        let item = part.GetItemHash();
        let left = 0;
        let right = ArraySize(items);
        while left < right {
          let middle = left + (right - left) / 2;
          if items[middle] < item {
            left = middle + 1;
          } else {
            right = middle;
          }
        }
        ArrayInsert(items, left, item);
      }
    }
    if ArraySize(items) == 0 {
      return 0ul;
    }
    let hash = 14695981039346656037ul;
    // 0xcbf29ce484222325
    let prime = 1099511628211ul;
    // 0x00000100000001B3
    let base = 256ul;
    for item in items {
      let i = 8;
      while i > 0 {
        hash = hash ^ item % base;
        hash *= prime;
        item /= base;
        i -= 1;
      }
    }
    return hash;
  }
}

class OutfitState {
  private let txex_catalogSink: ref<PresetCatalogSink>;

  public func TXEX_AttachCatalogSink(sink: ref<PresetCatalogSink>) {
    this.txex_catalogSink = sink;
    this.TXEX_PersistCatalog();
  }

  private func TXEX_PersistCatalog() {
    if !IsDefined(this.txex_catalogSink) {
      return;
    }
    let snapshot: array<ref<SavedPreset>>;
    for outfit in this.m_outfits {
      if !IsDefined(outfit) {
        return;
      }
      let saved = new SavedPreset();
      saved.id = outfit.GetName();
      saved.timestamp = outfit.TXEX_GetTimestamp();
      for part in outfit.GetParts() {
        if !IsDefined(part) {
          return;
        }
        let savedPart = new SavedPresetPart();
        savedPart.item = part.GetItemID();
        savedPart.slot = part.GetSlotID();
        ArrayPush(saved.parts, savedPart);
      }
      ArrayPush(snapshot, saved);
    }
    this.txex_catalogSink.Store(snapshot);
  }

  public func TXEX_ReplaceCatalog(outfits: array<ref<OutfitSet>>, opt quiet: Bool) {
    this.m_outfits = outfits;
    if !quiet {
      this.TXEX_PersistCatalog();
    }
  }

  private persistent let m_disabled: Bool;
  private persistent let m_active: Bool;
  private persistent let m_parts: array<ref<OutfitPart>>;
  private persistent let m_outfits: array<ref<OutfitSet>>;
  private persistent let m_mappings: array<ref<OutfitPart>>;
  private let m_hash: Uint64;

  public func IsDisabled() -> Bool {
    return this.m_disabled;
  }

  public func SetDisabled(state: Bool) {
    this.m_disabled = state;
  }

  public func IsActive() -> Bool {
    return this.m_active;
  }

  public func SetActive(state: Bool) {
    this.m_active = state;
  }

  public func GetParts() -> array<ref<OutfitPart>> {
    return this.m_parts;
  }

  public func HasPart(itemID: ItemID) -> Bool {
    return IsDefined(this.GetPart(itemID));
  }

  public func HasPart(slotID: TweakDBID) -> Bool {
    return IsDefined(this.GetPart(slotID));
  }

  public func GetPart(itemID: ItemID) -> ref<OutfitPart> {
    for part in this.m_parts {
      if IsDefined(part) && Equals(part.GetItemID(), itemID) {
        return part;
      }
    }
    return null;
  }

  public func GetPart(slotID: TweakDBID) -> ref<OutfitPart> {
    for part in this.m_parts {
      if IsDefined(part) && Equals(part.GetSlotID(), slotID) {
        return part;
      }
    }
    return null;
  }

  public func UpdatePart(itemID: ItemID, slotID: TweakDBID) {
    let updated = false;
    for part in this.m_parts {
      if IsDefined(part) && Equals(part.GetItemID(), itemID) {
        if Equals(part.GetSlotID(), slotID) {
          return;
        }
        part.SetSlotID(slotID);
        updated = true;
        break;
      }
    }
    for part in this.m_parts {
      if IsDefined(part) && Equals(part.GetSlotID(), slotID) {
        if updated {
          if NotEquals(part.GetItemID(), itemID) {
            ArrayRemove(this.m_parts, part);
          }
        } else {
          part.SetItemID(itemID);
          updated = true;
        }
        break;
      }
    }
    if !updated {
      ArrayPush(this.m_parts, OutfitPart.Create(itemID, slotID));
    }
    this.UpdateHash();
  }

  public func RemovePart(itemID: ItemID) -> Bool {
    for part in this.m_parts {
      if IsDefined(part) && Equals(part.GetItemID(), itemID) {
        ArrayRemove(this.m_parts, part);
        this.UpdateHash();
        return true;
      }
    }
    return false;
  }

  public func RemovePart(slotID: TweakDBID) -> Bool {
    for part in this.m_parts {
      if IsDefined(part) && Equals(part.GetSlotID(), slotID) {
        ArrayRemove(this.m_parts, part);
        this.UpdateHash();
        return true;
      }
    }
    return false;
  }

  public func ClearParts() {
    ArrayClear(this.m_parts);
    this.UpdateHash();
  }

  public func GetOutfits() -> array<ref<OutfitSet>> {
    return this.m_outfits;
  }

  public func GetOutfit(name: CName) -> ref<OutfitSet> {
    for outfit in this.m_outfits {
      if IsDefined(outfit) && Equals(outfit.GetName(), name) {
        return outfit;
      }
    }
    return null;
  }

  public func GetOutfitParts(name: CName) -> array<ref<OutfitPart>> {
    let outfit = this.GetOutfit(name);
    return IsDefined(outfit) ? outfit.GetParts() : [];
  }

  public func SaveOutfit(name: CName, overwrite: Bool, timestamp: Float) -> Bool {
    return this.SaveOutfit(name, this.m_parts, overwrite, timestamp);
  }

  public func SaveOutfit(name: CName, parts: array<ref<OutfitPart>>, overwrite: Bool, timestamp: Float) -> Bool {
    if !CanMutatePreset(name, true) {
      return false;
    }
    let outfit = this.GetOutfit(name);
    if IsDefined(outfit) {
      if !overwrite {
        return false;
      }
      outfit.SetParts(parts);
      this.TXEX_PersistCatalog();
      return true;
    }
    ArrayPush(this.m_outfits, OutfitSet.Create(name, timestamp, parts));
    this.TXEX_PersistCatalog();
    return true;
  }

  public func CopyOutfit(name: CName, from: CName, timestamp: Float) -> Bool {
    if IsReservedPreset(name) {
      return false;
    }
    let outfit = this.GetOutfit(from);
    if !IsDefined(outfit) {
      return false;
    }
    ArrayPush(this.m_outfits, OutfitSet.Clone(name, timestamp, outfit));
    this.TXEX_PersistCatalog();
    return true;
  }

  public func DeleteOutfit(name: CName) -> Bool {
    if !CanMutatePreset(name, false) {
      return false;
    }
    let outfit = this.GetOutfit(name);
    if !IsDefined(outfit) {
      return false;
    }
    ArrayRemove(this.m_outfits, outfit);
    this.TXEX_PersistCatalog();
    return true;
  }

  public func DeleteAllOutfits() -> Bool {
    let removed = false;
    let index = ArraySize(this.m_outfits) - 1;
    while index >= 0 {
      if !IsDefined(this.m_outfits[index]) || !IsReservedPreset(this.m_outfits[index].GetName()) {
        ArrayErase(this.m_outfits, index);
        removed = true;
      }
      index -= 1;
    }
    if removed {
      this.TXEX_PersistCatalog();
    }
    return removed;
  }

  public func IsOutfit(name: CName) -> Bool {
    let outfit = this.GetOutfit(name);
    return IsDefined(outfit) ? this.m_hash == outfit.GetHash() : false;
  }

  public func IsOutfit(hash: Uint64) -> Bool {
    return this.m_hash == hash;
  }

  public func GetMappings() -> array<ref<OutfitPart>> {
    return this.m_mappings;
  }

  public func UpdateMapping(itemID: ItemID, slotID: TweakDBID) {
    let updated = false;
    for mapping in this.m_mappings {
      if Equals(mapping.GetItemID(), itemID) {
        if Equals(mapping.GetSlotID(), slotID) {
          return;
        }
        mapping.SetSlotID(slotID);
        updated = true;
        break;
      }
    }
    if !updated {
      ArrayPush(this.m_mappings, OutfitPart.Create(itemID, slotID));
    }
  }

  public func UpdateHash() {
    this.m_hash = OutfitSet.MakeHash(this.m_parts);
  }

  public func Restore() {
    this.UpdateHash();
    for outfit in this.m_outfits {
      if IsDefined(outfit) {
        outfit.UpdateHash();
      }
    }
  }

  public static func Create() -> ref<OutfitState> {
    return new OutfitState();
  }
}

public class OutfitSystem extends ScriptableSystem {
  public func TXEX_CatalogBridgeVersion() -> Int32 = 2;

  public func TXEX_AttachCatalogSink(sink: ref<PresetCatalogSink>) {
    if IsDefined(this.m_state) {
      this.m_state.TXEX_AttachCatalogSink(sink);
    }
  }

  public func TXEX_ReadCatalog() -> ref<TXEX_StockCatalog> {
    if !IsDefined(this.m_state) || !IsDefined(this.m_player) {
      return null;
    }
    let snapshot = new TXEX_StockCatalog();
    snapshot.importedVanilla = this.m_firstUse;
    for outfit in this.m_state.GetOutfits() {
      if !IsDefined(outfit) {
        ArrayPush(snapshot.outfits, null);
      } else {
        ArrayPush(
          snapshot.outfits,
          TXEX_StockOutfit
            .Capture(outfit.GetName(), outfit.TXEX_GetTimestamp(), outfit.GetParts())
        );
      }
    }
    snapshot.active = this.m_state.IsActive();
    snapshot.activeOutfit = TXEX_StockOutfit
      .Capture(this.GetLastUsedOutfit(), 0.0, this.m_state.GetParts());
    snapshot.activeMatchesPreset = snapshot.active && this.m_state.IsOutfit(snapshot.activeOutfit.name);
    return snapshot;
  }

  private func TXEX_CatalogMatches(snapshot: ref<TXEX_StockCatalog>) -> Bool {
    let current = this.m_state.GetOutfits();
    if !IsDefined(snapshot)
      || !IsDefined(snapshot.activeOutfit)
      || NotEquals(snapshot.active, this.m_state.IsActive())
      || NotEquals(snapshot.activeOutfit.name, this.GetLastUsedOutfit())
      || !TXEX_StockOutfit
        .SameParts(snapshot.activeOutfit.parts, this.m_state.GetParts())
      || ArraySize(snapshot.outfits) != ArraySize(current) {
      return false;
    }
    let index = 0;
    while index < ArraySize(current) {
      let expected = snapshot.outfits[index];
      let actual = current[index];
      if NotEquals(IsDefined(expected), IsDefined(actual))
        || IsDefined(expected) && (NotEquals(expected.name, actual.GetName())
          || !(Equals(expected.timestamp, actual.TXEX_GetTimestamp())
            || NotEquals(expected.timestamp, expected.timestamp) && NotEquals(actual.TXEX_GetTimestamp(), actual.TXEX_GetTimestamp()))
          || !TXEX_StockOutfit.SameParts(expected.parts, actual.GetParts())) {
        return false;
      }
      index += 1;
    }
    return true;
  }

  // The caller supplies a validated replacement after backing up the expected catalog.
  // The current appearance and slot mappings are independent of this transaction.
  public func TXEX_ReplacePresetCatalog(
    expected: ref<TXEX_StockCatalog>,
    replacement: array<ref<TXEX_StockOutfit>>,
    activeName: CName,
    opt deactivate: Bool,
    opt quiet: Bool
  ) -> Bool {
    if !IsDefined(this.m_state)
      || !IsDefined(this.m_player)
      || this.IsBlocked()
      || !this.TXEX_CatalogMatches(expected) {
      return false;
    }
    let next: array<ref<OutfitSet>>;
    let names: array<CName>;
    let activeVerified = Equals(activeName, n"");
    for outfit in replacement {
      if !IsDefined(outfit)
        || Equals(outfit.name, n"")
        || ArrayContains(names, outfit.name)
        || !outfit.HasValidParts() {
        return false;
      }
      let stock = OutfitSet.TXEX_FromCatalog(outfit);
      if Equals(outfit.name, activeName) {
        activeVerified = this.m_state.IsActive() && this.m_state.IsOutfit(stock.GetHash());
      }
      ArrayPush(names, outfit.name);
      ArrayPush(next, stock);
    }
    if !activeVerified {
      return false;
    }
    if deactivate {
      this.Deactivate();
    }
    this.m_state.TXEX_ReplaceCatalog(next, quiet);
    this.SetLastUsedOutfit(activeName);
    if !quiet {
      this.TriggerOutfitListEvent();
    }
    return true;
  }

  private persistent let m_state: ref<OutfitState>;
  private let m_firstUse: Bool;
  private let m_lastUsedOutfit: CName;
  private let m_baseSlots: array<TweakDBID>;
  private let m_outfitSlots: array<TweakDBID>;
  private let m_managedSlots: array<TweakDBID>;
  private let m_managedAreas: array<gamedataEquipmentArea>;
  private let m_extraSlots: array<ExtraSlotConfig>;
  private let m_torsoSlots: array<TweakDBID>;
  private let m_player: wref<GameObject>;
  private let m_equipmentData: wref<EquipmentSystemPlayerData>;
  private let m_transactionSystem: wref<TransactionSystem>;
  private let m_attachmentSlotsListener: ref<AttachmentSlotsScriptListener>;
  private let m_delaySystem: wref<DelaySystem>;
  private let m_equipmentDef: wref<UI_EquipmentDef>;
  private let m_equipmentBlackboard: wref<IBlackboard>;

  private func OnAttach() {
    this.InitializeState();
    this.InitializeSlotsInfo();
    this.InitializeBlackboards();
    this.ApplyMappings();
  }

  private func OnDetach() {
    this.ResetMappings();
    this.UninitializeSystems();
  }

  private func OnRestored(saveVersion: Int32, gameVersion: Int32) {
    this.InitializePlayerAndSystems();
    this.CleanUpPreviewItems();
    this.MigrateState();
    if this.m_state.IsActive() {
      this.HideEquipment();
      this.EnableGarmentOffsets();
      this
        .m_delaySystem
        .DelayCallback(DelayedRestoreCallback.Create(this), 1.0 / 30.0, false);
    }
  }

  private func OnPlayerAttach(request: ref<PlayerAttachRequest>) {
    this.InitializePlayerAndSystems();
    this.ConvertClothingSets();
  }

  private func InitializeState() {
    this.m_firstUse = !IsDefined(this.m_state);
    if !IsDefined(this.m_state) {
      this.m_state = new OutfitState();
    } else {
      this.m_state.Restore();
    }
  }

  private func InitializeSlotsInfo() {
    for baseSlot in OutfitConfig.BaseSlots() {
      ArrayPush(this.m_baseSlots, baseSlot.slotID);
      ArrayPush(this.m_managedSlots, baseSlot.slotID);
      ArrayPush(this.m_managedAreas, baseSlot.equipmentArea);
    }
    this.m_extraSlots = OutfitConfig.OutfitSlots();
    for outfitSlot in this.m_extraSlots {
      ArrayPush(this.m_outfitSlots, outfitSlot.slotID);
      ArrayPush(this.m_managedSlots, outfitSlot.slotID);
      if ArrayContains(outfitSlot.relatedSlotIDs, t"AttachmentSlots.Torso")
        || ArrayContains(outfitSlot.relatedSlotIDs, t"AttachmentSlots.Chest") {
        ArrayPush(this.m_torsoSlots, outfitSlot.slotID);
      }
    }
  }

  private func InitializeBlackboards() {
    this.m_equipmentDef = GetAllBlackboardDefs().UI_Equipment;
    this.m_equipmentBlackboard = GameInstance
      .GetBlackboardSystem(this.GetGameInstance())
      .Get(this.m_equipmentDef);
  }

  private func InitializePlayerAndSystems() {
    if !IsDefined(this.m_player) {
      this.m_player = GameInstance
        .GetPlayerSystem(this.GetGameInstance())
        .GetLocalPlayerMainGameObject();
      this.m_equipmentData = EquipmentSystem.GetData(this.m_player);
      this.m_transactionSystem = GameInstance.GetTransactionSystem(this.GetGameInstance());
      this.m_attachmentSlotsListener = this
        .m_transactionSystem
        .RegisterAttachmentSlotListener(this.m_player, PlayerSlotsCallback.Create(this));
      this.m_delaySystem = GameInstance.GetDelaySystem(this.GetGameInstance());
    }
  }

  private func UninitializeSystems() {
    if IsDefined(this.m_attachmentSlotsListener) {
      this
        .m_transactionSystem
        .UnregisterAttachmentSlotListener(this.m_player, this.m_attachmentSlotsListener);
    }
  }

  private func ConvertClothingSets() {
    if this.m_firstUse {
      let clothingSets = ExtractClothingSets(this.GetGameInstance());
      for clothingSet in clothingSets {
        let outfitParts: array<ref<OutfitPart>>;
        for clothingItem in clothingSet.clothingList {
          if ItemID.IsValid(clothingItem.visualItem) && !clothingItem.isHidden {
            let itemID = clothingItem.visualItem;
            let slotID = this.GetItemSlot(itemID);
            if this.IsOutfitSlot(slotID) {
              ArrayPush(outfitParts, OutfitPart.Create(itemID, slotID));
            }
          }
        }
        if ArraySize(outfitParts) > 0 {
          let outfitName = StringToName("WARDROBE SET " + ToString(clothingSet.setID));
          this
            .m_state
            .SaveOutfit(outfitName, outfitParts, false, this.GetTimestamp());
        }
      }
    }
  }

  private func GetTimestamp() -> Float {
    return EngineTime.ToFloat(GameInstance.GetPlaythroughTime(this.GetGameInstance()));
  }

  private func AddItemToState(itemID: ItemID, slotID: TweakDBID) {
    this.m_state.UpdatePart(itemID, slotID);
  }

  private func RemoveItemFromState(itemID: ItemID) {
    this.m_state.RemovePart(itemID);
  }

  private func RemoveSlotFromState(slotID: TweakDBID) {
    this.m_state.RemovePart(slotID);
  }

  private func RemoveAllItemsFromState() {
    this.m_state.ClearParts();
  }

  private func CleanUpPreviewItems() {
    let playerItems: array<wref<gameItemData>>;
    if this.m_transactionSystem.GetItemList(this.m_player, playerItems) {
      for itemData in playerItems {
        let itemID = itemData.GetID();
        if ItemID.HasFlag(itemID, gameEItemIDFlag.Preview) {
          this.m_transactionSystem.RemoveItem(this.m_player, itemID, 1);
        }
      }
    }
  }

  private func MigrateState() {
    for part in this.m_state.GetParts() {
      if IsDefined(part) {
        let itemID = part.GetItemID();
        let slotID = this.GetItemSlot(itemID);
        if NotEquals(slotID, part.GetSlotID()) {
          if this.IsOutfitSlot(slotID) {
            this.m_state.UpdatePart(itemID, slotID);
          } else {
            this.m_state.RemovePart(itemID);
          }
        }
      }
    }
  }

  private func AttachVisualToSlot(itemID: ItemID, slotID: TweakDBID) {
    let randomID = ItemID.FromTDBID(ItemID.GetTDBID(itemID));
    let previewID = this.m_transactionSystem.CreatePreviewItemID(randomID);
    this.m_transactionSystem.GivePreviewItemByItemID(this.m_player, randomID);
    this
      .m_transactionSystem
      .AddItemToSlot(this.m_player, slotID, previewID, true);
    this.m_equipmentData.SendEquipAudioEvents(previewID);
    this.TriggerAttachmentEvent(itemID, slotID);
    this.UpdateBlackboard(itemID, slotID);
  }

  private func DetachVisualFromSlot(itemID: ItemID, slotID: TweakDBID) {
    let itemObject = this.m_transactionSystem.GetItemInSlot(this.m_player, slotID);
    if IsDefined(itemObject) {
      let previewID = itemObject.GetItemID();
      this.m_transactionSystem.RemoveItemFromSlot(this.m_player, slotID);
      this.m_transactionSystem.RemoveItem(this.m_player, previewID, 1);
      this.m_equipmentData.SendUnequipAudioEvents(previewID);
    }
    this.TriggerDetachmentEvent(itemID, slotID);
    this.UpdateBlackboard(slotID);
  }

  private func AttachAllVisualsToSlots(opt refresh: Bool) {
    for part in this.m_state.GetParts() {
      if IsDefined(part) && this.IsOutfitSlot(part.GetSlotID()) && this.IsEquippable(part.GetItemID()) {
        this.AttachVisualToSlot(part.GetItemID(), part.GetSlotID());
        if refresh {
          this.RefreshSlotAttachment(part.GetSlotID());
        }
      }
    }
  }

  private func DetachAllVisualsFromSlots(opt refresh: Bool) {
    for part in this.m_state.GetParts() {
      if IsDefined(part) && this.IsOutfitSlot(part.GetSlotID()) {
        this.DetachVisualFromSlot(part.GetItemID(), part.GetSlotID());
        if refresh {
          this.RefreshSlotAttachment(part.GetSlotID());
        }
      }
    }
  }

  private func ReattachVisualInSlot(slotID: TweakDBID) {
    let part = this.m_state.GetPart(slotID);
    if IsDefined(part) {
      let itemObject = this.m_transactionSystem.GetItemInSlot(this.m_player, slotID);
      if IsDefined(itemObject) {
        let previewID = itemObject.GetItemID();
        this.m_transactionSystem.RemoveItemFromSlot(this.m_player, slotID);
        this
          .m_delaySystem
          .DelayCallback(
            DelayedAttachCallback
              .Create(this.m_transactionSystem, this.m_player, slotID, previewID),
            1.0 / 30.0,
            false
          );
      }
    }
  }

  private func RefreshSlotAttachment(slotID: TweakDBID) {
    this.m_transactionSystem.RefreshAttachment(this.m_player, slotID);
  }

  private func EnableGarmentOffsets() {
    ArchiveXL.EnableGarmentOffsets();
  }

  private func DisableGarmentOffsets() {
    ArchiveXL.DisableGarmentOffsets();
  }

  private func HideEquipment() {
    this.m_equipmentData.UnlockVisualChanges();
    this
      .m_equipmentData
      .UnequipItem(
        this.m_equipmentData.GetEquipAreaIndex(gamedataEquipmentArea.Outfit),
        0,
        false
      );
    for baseSlot in OutfitConfig.BaseSlots() {
      this.m_equipmentData.ClearVisuals(baseSlot.equipmentArea);
    }
    this.m_equipmentData.LockVisualChanges();
  }

  private func ShowEquipment() {
    this.m_equipmentData.UnlockVisualChanges();
    for baseSlot in OutfitConfig.BaseSlots() {
      this.m_equipmentData.UnequipVisuals(baseSlot.equipmentArea);
    }
    this.m_equipmentData.LockVisualChanges();
  }

  private func CloneEquipment(opt ignoreItemID: ItemID, opt ignoreSlotID: TweakDBID) {
    for baseSlotID in this.m_baseSlots {
      let itemObject = this.m_transactionSystem.GetItemInSlot(this.m_player, baseSlotID);
      if IsDefined(itemObject) {
        let itemID = itemObject.GetItemID();
        if NotEquals(itemID, ignoreItemID) {
          let slotID = this.GetItemSlot(itemID);
          if this.IsOutfitSlot(slotID) && NotEquals(slotID, ignoreSlotID) {
            this.EquipItem(itemID, slotID);
            this.RefreshSlotAttachment(slotID);
          }
        }
      }
    }
  }

  private func GetEquipmentParts() -> array<ref<OutfitPart>> {
    let parts: array<ref<OutfitPart>>;
    for baseSlot in OutfitConfig.BaseSlots() {
      let itemID = this.m_equipmentData.GetActiveItem(baseSlot.equipmentArea);
      if ItemID.IsValid(itemID) {
        let visualTag = this.m_equipmentData.GetVisualTagByAreaType(baseSlot.equipmentArea);
        let forceHide = this.m_equipmentData.IsVisualTagActive(visualTag);
        if !forceHide {
          ArrayPush(parts, OutfitPart.Create(itemID, baseSlot.slotID));
        }
      }
    }
    return parts;
  }

  private func UpdateBlackboard(slotID: TweakDBID) {
    this.UpdateBlackboard(ItemID.None(), slotID);
  }

  private func UpdateBlackboard(itemID: ItemID, slotID: TweakDBID) {
    this
      .m_equipmentBlackboard
      .SetInt(this.m_equipmentDef.areaChangedSlotIndex, 0);
    this
      .m_equipmentBlackboard
      .SetInt(
        this.m_equipmentDef.areaChanged,
        EnumInt(gamedataEquipmentArea.Invalid),
        true
      );
    this
      .m_equipmentBlackboard
      .SetVariant(this.m_equipmentDef.itemEquipped, ToVariant(itemID), true);
    let modifiedArea: SPaperdollEquipData;
    modifiedArea.equipped = ItemID.IsValid(itemID);
    modifiedArea.placementSlot = slotID;
    this
      .m_equipmentBlackboard
      .SetVariant(this.m_equipmentDef.lastModifiedArea, ToVariant(modifiedArea), true);
    this.m_equipmentBlackboard.FireCallbacks();
  }

  private func SetLastUsedOutfit(outfitName: CName) {
    this.m_lastUsedOutfit = outfitName;
  }

  public func GetLastUsedOutfit() -> CName {
    if !this.m_state.IsActive() {
      return n"";
    }
    return this.m_lastUsedOutfit;
  }

  public func UpdateLastUsedOutfit() {
    if !this.m_state.IsActive() {
      this.m_lastUsedOutfit = n"";
      return;
    }
    if this.m_state.IsOutfit(this.m_lastUsedOutfit) {
      return;
    }
    for outfit in this.m_state.GetOutfits() {
      if this.m_state.IsOutfit(outfit.GetName()) {
        this.m_lastUsedOutfit = outfit.GetName();
        return;
      }
    }
  }

  public func TXEX_RememberEquippedOutfit(name: CName) {
    if this.m_state.IsActive() && this.m_state.IsOutfit(name) {
      this.SetLastUsedOutfit(name);
    }
  }

  private func TriggerActivationEvent(opt outfitName: CName) {
    let event = new OutfitUpdated();
    event.isActive = true;
    event.outfitName = outfitName;
    GameInstance.GetUISystem(this.GetGameInstance()).QueueEvent(event);
  }

  private func TriggerDeactivationEvent() {
    let event = new OutfitUpdated();
    event.isActive = false;
    GameInstance.GetUISystem(this.GetGameInstance()).QueueEvent(event);
  }

  private func TriggerAttachmentEvent(itemID: ItemID, slotID: TweakDBID) {
    let event = new OutfitPartUpdated();
    event.itemID = itemID;
    event.itemName = this.GetItemName(itemID);
    event.slotID = slotID;
    event.slotName = this.GetSlotName(slotID);
    event.isEquipped = true;
    GameInstance.GetUISystem(this.GetGameInstance()).QueueEvent(event);
  }

  private func TriggerDetachmentEvent(itemID: ItemID, slotID: TweakDBID) {
    let event = new OutfitPartUpdated();
    event.itemID = itemID;
    event.itemName = this.GetItemName(itemID);
    event.slotID = slotID;
    event.slotName = this.GetSlotName(slotID);
    event.isEquipped = false;
    GameInstance.GetUISystem(this.GetGameInstance()).QueueEvent(event);
  }

  public func TriggerOutfitListEvent() {
    GameInstance
      .GetUISystem(this.GetGameInstance())
      .QueueEvent(new OutfitListUpdated());
  }

  private func TriggerMappingEvent() {
    GameInstance
      .GetUISystem(this.GetGameInstance())
      .QueueEvent(new OutfitMappingUpdated());
  }

  public func IsBlocked() -> Bool {
    if this.m_state.IsDisabled() {
      return true;
    }
    let outfitItem = this
      .m_transactionSystem
      .GetItemInSlot(this.m_player, t"AttachmentSlots.Outfit");
    if IsDefined(outfitItem) && outfitItem.GetItemData().HasTag(n"UnequipBlocked") {
      return true;
    }
    return false;
  }

  public func IsDisabled() -> Bool {
    return this.m_state.IsDisabled();
  }

  public func Enable() {
    this.m_state.SetDisabled(false);
  }

  public func Disable() {
    this.m_state.SetDisabled(true);
  }

  public func IsActive() -> Bool {
    return this.m_state.IsActive();
  }

  public func Activate() {
    if this.IsBlocked() {
      return;
    }
    if !this.m_state.IsActive() {
      this.HideEquipment();
      this.m_state.SetActive(true);
      this.m_state.ClearParts();
      this.EnableGarmentOffsets();
      this.CloneEquipment();
      this.UpdateLastUsedOutfit();
      this.TriggerActivationEvent();
    }
  }

  private func ActivateWithoutClone() {
    if this.IsBlocked() {
      return;
    }
    if !this.m_state.IsActive() {
      this.HideEquipment();
      this.m_state.SetActive(true);
      this.m_state.ClearParts();
      this.EnableGarmentOffsets();
      this.UpdateLastUsedOutfit();
      this.TriggerActivationEvent();
    }
  }

  private func ActivateWithoutSlot(slotID: TweakDBID) {
    if this.IsBlocked() {
      return;
    }
    if !this.m_state.IsActive() {
      this.HideEquipment();
      this.m_state.SetActive(true);
      this.m_state.ClearParts();
      this.EnableGarmentOffsets();
      this.CloneEquipment(ItemID.None(), slotID);
      this.UpdateLastUsedOutfit();
      this.TriggerActivationEvent();
    }
  }

  private func ActivateWithoutItem(itemID: ItemID) {
    if this.IsBlocked() {
      return;
    }
    if !this.m_state.IsActive() {
      this.HideEquipment();
      this.m_state.SetActive(true);
      this.m_state.ClearParts();
      this.EnableGarmentOffsets();
      this.CloneEquipment(itemID, TDBID.None());
      this.UpdateLastUsedOutfit();
      this.TriggerActivationEvent();
    }
  }

  public func Reactivate() {
    if this.IsBlocked() {
      return;
    }
    if !this.m_state.IsActive() {
      this.HideEquipment();
      this.m_state.SetActive(true);
      this.EnableGarmentOffsets();
      this.AttachAllVisualsToSlots(true);
      this.UpdateLastUsedOutfit();
      this.TriggerActivationEvent();
    }
  }

  public func Deactivate() {
    if this.m_state.IsActive() {
      this.m_state.SetActive(false);
      this.DisableGarmentOffsets();
      this.ShowEquipment();
      this.DetachAllVisualsFromSlots(false);
      this.UpdateLastUsedOutfit();
      this.TriggerDeactivationEvent();
    }
  }

  public func GetItemSlot(recordID: TweakDBID) -> TweakDBID {
    let supportedSlots = TweakDBInterface.GetForeignKeyArray(recordID + t".placementSlots");
    return ArraySize(supportedSlots) > 0 ? ArrayLast(supportedSlots) : TDBID.None();
  }

  public func GetItemSlot(itemID: ItemID) -> TweakDBID {
    return ItemID.IsValid(itemID) ? this.GetItemSlot(ItemID.GetTDBID(itemID)) : TDBID.None();
  }

  public func IsOccupied(slotID: TweakDBID) -> Bool {
    return this.m_state.IsActive() && this.m_state.HasPart(slotID);
  }

  public func IsEquipped(itemID: ItemID) -> Bool {
    return this.m_state.IsActive() && this.m_state.HasPart(itemID);
  }

  public func IsEquippable(recordID: TweakDBID) -> Bool {
    let itemRecord = TweakDBInterface.GetItemRecord(recordID);
    if !IsDefined(itemRecord) {
      return false;
    }
    let category = itemRecord.ItemCategory();
    if !IsDefined(category) || !Equals(category.Type(), gamedataItemCategory.Clothing) {
      return false;
    }
    if !this.IsOutfitSlot(this.GetItemSlot(recordID)) {
      return false;
    }
    return true;
  }

  public func IsEquippable(itemID: ItemID) -> Bool {
    if !ItemID.IsValid(itemID) {
      return false;
    }
    return this.IsEquippable(ItemID.GetTDBID(itemID));
  }

  public func IsEquippable(recordID: TweakDBID, slotID: TweakDBID) -> Bool {
    return this.IsEquippable(recordID) && this.GetItemSlot(recordID) == slotID;
  }

  public func IsEquippable(itemID: ItemID, slotID: TweakDBID) -> Bool {
    return this.IsEquippable(itemID) && this.GetItemSlot(itemID) == slotID;
  }

  public func EquipItem(recordID: TweakDBID, opt slotID: TweakDBID) -> Bool {
    if !this.IsEquippable(recordID) {
      return false;
    }
    let itemID = this.GiveItem(recordID);
    return this.EquipItem(itemID, slotID);
  }

  public func EquipItem(itemID: ItemID, opt slotID: TweakDBID) -> Bool {
    if this.IsBlocked() {
      return false;
    }
    if TDBID.IsValid(slotID) {
      if !this.IsEquippable(itemID, slotID) {
        return false;
      }
    } else {
      if !this.IsEquippable(itemID) {
        return false;
      }
      slotID = this.GetItemSlot(itemID);
    }
    this.ActivateWithoutSlot(slotID);
    this.UnequipItem(itemID);
    this.UnequipSlot(slotID);
    this.AddItemToState(itemID, slotID);
    this.AttachVisualToSlot(itemID, slotID);
    this.UpdateLastUsedOutfit();
    return true;
  }

  public func UnequipItem(recordID: TweakDBID) -> Bool {
    if this.IsBlocked() {
      return false;
    }
    let itemData = this.m_transactionSystem.GetItemDataByTDBID(this.m_player, recordID);
    if !IsDefined(itemData) {
      return false;
    }
    return this.UnequipItem(itemData.GetID());
  }

  public func UnequipItem(itemID: ItemID) -> Bool {
    if this.IsBlocked() {
      return false;
    }
    this.ActivateWithoutItem(itemID);
    let part = this.m_state.GetPart(itemID);
    if !IsDefined(part) {
      return false;
    }
    let slotID = part.GetSlotID();
    this.RemoveItemFromState(itemID);
    this.DetachVisualFromSlot(itemID, slotID);
    this.UpdateLastUsedOutfit();
    return true;
  }

  public func UnequipSlot(slotID: TweakDBID) -> Bool {
    if this.IsBlocked() {
      return false;
    }
    this.ActivateWithoutSlot(slotID);
    let part = this.m_state.GetPart(slotID);
    if !IsDefined(part) {
      return false;
    }
    let itemID = part.GetItemID();
    this.RemoveItemFromState(itemID);
    this.DetachVisualFromSlot(itemID, slotID);
    this.UpdateLastUsedOutfit();
    return true;
  }

  public func UnequipAll() {
    if this.IsBlocked() {
      return;
    }
    if this.m_state.IsActive() {
      for part in this.m_state.GetParts() {
        if IsDefined(part) && this.IsOutfitSlot(part.GetSlotID()) {
          this.RemoveItemFromState(part.GetItemID());
          this.DetachVisualFromSlot(part.GetItemID(), part.GetSlotID());
        }
      }
      this.UpdateLastUsedOutfit();
    } else {
      this.ActivateWithoutClone();
    }
  }

  public func AssignItem(itemID: ItemID, slotID: TweakDBID) -> Bool {
    if !this.IsEquippable(itemID) || !this.IsOutfitSlot(slotID) {
      return false;
    }
    let oldSlotID = this.GetItemSlot(itemID);
    if Equals(slotID, oldSlotID) {
      return false;
    }
    this.m_state.UpdateMapping(itemID, slotID);
    this.ApplyMapping(itemID, slotID);
    this.TriggerMappingEvent();
    if this.IsEquipped(itemID) {
      this.DetachVisualFromSlot(itemID, oldSlotID);
      this
        .m_delaySystem
        .DelayCallback(DelayedEquipCallback.Create(this, itemID), 1.0 / 30.0, false);
    }
    return true;
  }

  private func ApplyMapping(itemID: ItemID, slotID: TweakDBID) {
    let record = TweakDBInterface.GetClothingRecord(ItemID.GetTDBID(itemID));
    if !IsDefined(record) {
      return;
    }
    for outfitSlot in this.m_extraSlots {
      if Equals(outfitSlot.slotID, slotID) {
        let placementSlots = TweakDBInterface.GetForeignKeyArray(record.GetID() + t".placementSlots");
        ArrayResize(placementSlots, 2);
        if NotEquals(outfitSlot.slotID, ArrayLast(placementSlots)) {
          ArrayPush(placementSlots, outfitSlot.slotID);
        }
        TweakDBManager
          .SetFlat(record.GetID() + t".placementSlots", placementSlots);
        TweakDBManager
          .SetFlat(record.GetID() + t".garmentOffset", outfitSlot.garmentOffset);
        TweakDBManager.UpdateRecord(record.GetID());
        break;
      }
    }
  }

  private func ResetMapping(itemID: ItemID) {
    let record = TweakDBInterface.GetClothingRecord(ItemID.GetTDBID(itemID));
    if !IsDefined(record) {
      return;
    }
    let placementSlots = TweakDBInterface.GetForeignKeyArray(record.GetID() + t".placementSlots");
    ArrayResize(placementSlots, 2);
    //ArrayPop(placementSlots);
    let previousSlotID = ArrayLast(placementSlots);
    for outfitSlot in this.m_extraSlots {
      if Equals(outfitSlot.slotID, previousSlotID) {
        TweakDBManager
          .SetFlat(record.GetID() + t".placementSlots", placementSlots);
        TweakDBManager
          .SetFlat(record.GetID() + t".garmentOffset", outfitSlot.garmentOffset);
        TweakDBManager.UpdateRecord(record.GetID());
        break;
      }
    }
  }

  private func ApplyMappings() {
    for mapping in this.m_state.GetMappings() {
      this.ApplyMapping(mapping.GetItemID(), mapping.GetSlotID());
    }
  }

  private func ResetMappings() {
    for mapping in this.m_state.GetMappings() {
      this.ResetMapping(mapping.GetItemID());
    }
  }

  public func IsEquipped(name: CName) -> Bool {
    return this.m_state.IsActive() ? this.m_state.IsOutfit(name) : Equals(name, n"");
  }

  public func HasOutfit(name: CName) -> Bool {
    return IsDefined(this.m_state.GetOutfit(name));
  }

  // Apply usable parts using current slot mappings. A missing clothing mod
  // leaves its IDs in the saved preset so the pieces can become available
  // again. Only a complete match counts as selected.
  public func LoadOutfit(name: CName) -> Bool {
    if this.IsBlocked() {
      return false;
    }
    let outfit = this.m_state.GetOutfit(name);
    if !IsDefined(outfit) {
      return false;
    }
    let parts = outfit.GetParts();
    Info("Wardrobe", s"preset_load phase=begin id=\(name) parts=\(ArraySize(parts))");
    this.ActivateWithoutClone();
    let skipped = ApplyAvailableOutfitParts(this, parts);
    let selected = skipped == 0 && this.IsEquipped(name) ? name : n"";
    this.SetLastUsedOutfit(selected);
    this.TriggerActivationEvent(selected);
    Info("Wardrobe", s"preset_load phase=end id=\(name) skipped=\(skipped) selected=\(selected)");
    return true;
  }

  public func TXEX_CurrentAppearance() -> array<ref<OutfitPart>> {
    let result: array<ref<OutfitPart>>;
    let parts = this.IsActive() ? this.m_state.GetParts() : this.GetEquipmentParts();
    for part in parts {
      ArrayPush(result, OutfitPart.Clone(part));
    }
    return result;
  }

  public func TXEX_ApplyAppearance(parts: array<ref<OutfitPart>>, name: CName) -> Bool {
    if this.IsBlocked() {
      return false;
    }
    let slots = this.GetOutfitSlots();
    let wanted: array<TweakDBID>;
    for part in parts {
      let slot = this.GetItemSlot(part.GetItemID());
      if !this.IsOutfitSlot(slot) || ArrayContains(wanted, slot) {
        return false;
      }
      ArrayPush(wanted, slot);
    }
    this.ActivateWithoutClone();
    for part in parts {
      let slot = this.GetItemSlot(part.GetItemID());
      if !this.IsEquipped(part.GetItemID()) && !this.EquipItem(part.GetItemID(), slot) {
        return false;
      }
      ArrayRemove(slots, slot);
    }
    for slot in slots {
      if this.IsOccupied(slot) && !this.UnequipSlot(slot) {
        return false;
      }
    }
    this.SetLastUsedOutfit(this.IsEquipped(name) ? name : n"");
    this.TriggerActivationEvent(this.GetLastUsedOutfit());
    return true;
  }

  public func AddOutfit(name: CName, parts: array<ref<OutfitPart>>, opt overwrite: Bool) -> Bool {
    return this.m_state.SaveOutfit(name, parts, overwrite, this.GetTimestamp());
  }

  public func SaveOutfit(name: CName, opt overwrite: Bool) -> Bool {
    if !CanMutatePreset(name, true) {
      return false;
    }
    this.Activate();
    return this.m_state.SaveOutfit(name, overwrite, this.GetTimestamp());
  }

  public func CopyOutfit(name: CName, from: CName) -> Bool {
    return this.m_state.CopyOutfit(name, from, this.GetTimestamp());
  }

  public func DeleteOutfit(name: CName) -> Bool {
    return this.m_state.DeleteOutfit(name);
  }

  public func DeleteAllOutfits() -> Bool {
    this.TriggerOutfitListEvent();
    return this.m_state.DeleteAllOutfits();
  }

  public func GetOutfits() -> array<CName> {
    let names: array<CName>;
    let keys: array<String>;
    for outfit in this.m_state.GetOutfits() {
      if IsDefined(outfit) {
        let name = outfit.GetName();
        let key = NameToString(name);
        let index = 0;
        while index < ArraySize(keys) && StrCmp(key, keys[index]) > 0 {
          index += 1;
        }
        ArrayInsert(names, index, name);
        ArrayInsert(keys, index, key);
      }
    }
    return names;
  }

  public func GetOutfitParts(name: CName) -> array<ref<OutfitPart>> {
    return this.m_state.GetOutfitParts(name);
  }

  public func GiveItem(recordID: TweakDBID) -> ItemID {
    let itemID: ItemID;
    let itemData = this.m_transactionSystem.GetItemDataByTDBID(this.m_player, recordID);
    if IsDefined(itemData) {
      itemID = itemData.GetID();
    } else {
      itemID = ItemID.FromTDBID(recordID);
      this
        .m_transactionSystem
        .GiveItem(this.m_player, itemID, 1, TweakDBInterface.GetItemRecord(recordID).Tags());
    }
    return itemID;
  }

  public func GiveItem(itemID: ItemID) -> ItemID {
    let recordID: TweakDBID;
    let itemData = this.m_transactionSystem.GetItemData(this.m_player, itemID);
    if IsDefined(itemData) {
      itemID = itemData.GetID();
    } else {
      recordID = ItemID.GetTDBID(itemID);
      itemData = this.m_transactionSystem.GetItemDataByTDBID(this.m_player, recordID);
      if IsDefined(itemData) {
        itemID = itemData.GetID();
      } else {
        this
          .m_transactionSystem
          .GiveItem(
            this.m_player,
            itemID,
            1,
            TweakDBInterface.GetItemRecord(recordID).Tags()
          );
      }
    }
    return itemID;
  }

  public func EquipPuppetItem(puppet: ref<gamePuppet>, itemID: ItemID) {
    let slotID = this.GetItemSlot(itemID);
    let previewID = this.m_transactionSystem.CreatePreviewItemID(itemID);
    this.m_transactionSystem.GivePreviewItemByItemID(puppet, itemID);
    this.m_transactionSystem.AddItemToSlot(puppet, slotID, previewID, true);
  }

  public func UnequipPuppetItem(puppet: ref<gamePuppet>, itemID: ItemID) {
    let slotID = this.GetItemSlot(itemID);
    let previewID = this.m_transactionSystem.CreatePreviewItemID(itemID);
    this.m_transactionSystem.RemoveItemFromSlot(puppet, slotID);
    this.m_transactionSystem.RemoveItem(puppet, previewID, 1);
  }

  public func EquipPuppetOutfit(puppet: ref<gamePuppet>, opt items: script_ref<array<ItemID>>) {
    this.EquipPuppetOutfit(puppet, this.m_state.IsActive(), items);
  }

  public func EquipPuppetOutfit(puppet: ref<gamePuppet>, useOutfit: Bool, opt items: script_ref<array<ItemID>>) {
    if useOutfit {
      this.EquipPuppetParts(puppet, this.m_state.GetParts(), items);
    } else {
      this.EquipPuppetParts(puppet, this.GetEquipmentParts(), items);
    }
  }

  public func EquipPuppetOutfit(
    puppet: ref<gamePuppet>,
    outfitName: CName,
    opt items: script_ref<array<ItemID>>
  ) {
    if NotEquals(outfitName, n"") {
      let outfit = this.m_state.GetOutfit(outfitName);
      if IsDefined(outfit) {
        this.EquipPuppetParts(puppet, outfit.GetParts(), items);
      }
    } else {
      this.EquipPuppetParts(puppet, this.GetEquipmentParts(), items);
    }
  }

  private func EquipPuppetParts(
    puppet: ref<gamePuppet>,
    parts: array<ref<OutfitPart>>,
    opt items: script_ref<array<ItemID>>
  ) {
    for slotID in this.m_managedSlots {
      this.m_transactionSystem.RemoveItemFromSlot(puppet, slotID);
    }
    for part in parts {
      let itemID = part.GetItemID();
      let slotID = part.GetSlotID();
      if !this.IsBaseSlot(slotID) {
        slotID = this.GetItemSlot(itemID);
      }
      let previewID = this.m_transactionSystem.CreatePreviewItemID(itemID);
      this.m_transactionSystem.GivePreviewItemByItemID(puppet, itemID);
      this.m_transactionSystem.AddItemToSlot(puppet, slotID, previewID, true);
      ArrayPush(Deref(items), previewID);
    }
  }

  public func UpdatePuppetFromBlackboard(puppet: ref<gamePuppet>) -> Bool {
    if !IsDefined(puppet) {
      return false;
    }
    let modifiedArea = FromVariant<SPaperdollEquipData>(this.m_equipmentBlackboard.GetVariant(this.m_equipmentDef.lastModifiedArea));
    let slotID = modifiedArea.placementSlot;
    if !this.IsOutfitSlot(slotID) {
      return this.IsBaseSlot(slotID) ? this.m_state.IsActive() : false;
    }
    let itemID = FromVariant<ItemID>(this.m_equipmentBlackboard.GetVariant(this.m_equipmentDef.itemEquipped));
    let itemObject = this.m_transactionSystem.GetItemInSlot(puppet, slotID);
    if IsDefined(itemObject) {
      let previewID = itemObject.GetItemID();
      if Equals(previewID, itemID) {
        return true;
      }
      this.m_transactionSystem.RemoveItemFromSlot(puppet, slotID);
      this.m_transactionSystem.RemoveItem(puppet, previewID, 1);
    }
    if ItemID.IsValid(itemID) && modifiedArea.equipped {
      let previewID = this.m_transactionSystem.CreatePreviewItemID(itemID);
      this.m_transactionSystem.GivePreviewItemByItemID(puppet, itemID);
      this.m_transactionSystem.AddItemToSlot(puppet, slotID, previewID, true);
    }
    return true;
  }

  public func IsBaseSlot(slotID: TweakDBID) -> Bool {
    return ArrayContains(this.m_baseSlots, slotID);
  }

  public func IsOutfitSlot(slotID: TweakDBID) -> Bool {
    return ArrayContains(this.m_outfitSlots, slotID);
  }

  public func IsManagedSlot(slotID: TweakDBID) -> Bool {
    return ArrayContains(this.m_managedSlots, slotID);
  }

  public func IsManagedArea(area: gamedataEquipmentArea) -> Bool {
    return ArrayContains(this.m_managedAreas, area);
  }

  public func GetTorsoOutfitSlots() -> array<TweakDBID> {
    return this.m_torsoSlots;
  }

  public func GetOutfitSlots() -> array<TweakDBID> {
    return this.m_outfitSlots;
  }

  public func GetUsedSlots() -> array<TweakDBID> {
    let slots: array<TweakDBID>;
    for part in this.m_state.GetParts() {
      ArrayPush(slots, part.GetSlotID());
    }
    return slots;
  }

  public func GetSlotName(slotID: TweakDBID) -> String {
    let key = TweakDBInterface.GetAttachmentSlotRecord(slotID).LocalizedName();
    let name = GetLocalizedTextByKey(StringToName(key));
    return NotEquals(name, "") ? name : key;
  }

  public func GetItemName(itemID: ItemID) -> String {
    if !ItemID.IsValid(itemID) {
      return "";
    }
    let record = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(itemID));
    return IsDefined(record) ? GetLocalizedTextByKey(record.DisplayName()) : "";
  }

  public static func GetInstance(game: GameInstance) -> ref<OutfitSystem> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(NameOf<OutfitSystem>()) as OutfitSystem;
  }
}

public class PlayerSlotsCallback extends AttachmentSlotsScriptCallback {
  private let m_system: wref<OutfitSystem>;

  public func OnItemEquipped(slotID: TweakDBID, itemID: ItemID) -> Void {
    if this.m_system.IsActive() && ItemID.IsValid(itemID) {
      if Equals(slotID, t"AttachmentSlots.Outfit") {
        this.m_system.Deactivate();
      }
    }
  }

  public func OnItemEquippedVisual(slotID: TweakDBID, itemID: ItemID) -> Void {
    if this.m_system.IsActive() && ItemID.IsValid(itemID) {
      if this.m_system.IsBaseSlot(slotID) {
        this.m_system.ReattachVisualInSlot(this.m_system.GetItemSlot(itemID));
      }
    }
  }

  public func OnItemUnequippedComplete(slotID: TweakDBID, itemID: ItemID) -> Void {
    if this.m_system.IsActive() && ItemID.IsValid(itemID) {
      if this.m_system.IsBaseSlot(slotID) {
        this.m_system.ReattachVisualInSlot(this.m_system.GetItemSlot(itemID));
      }
    }
  }

  public static func Create(system: ref<OutfitSystem>) -> ref<PlayerSlotsCallback> {
    let self = new PlayerSlotsCallback();
    self.m_system = system;
    return self;
  }
}

class DelayedRestoreCallback extends DelayCallback {
  private let m_system: wref<OutfitSystem>;

  public func Call() {
    this.m_system.AttachAllVisualsToSlots();
  }

  public static func Create(system: ref<OutfitSystem>) -> ref<DelayedRestoreCallback> {
    let self = new DelayedRestoreCallback();
    self.m_system = system;
    return self;
  }
}

class DelayedEquipCallback extends DelayCallback {
  private let m_system: wref<OutfitSystem>;
  private let m_itemID: ItemID;

  public func Call() {
    this.m_system.EquipItem(this.m_itemID);
  }

  public static func Create(system: ref<OutfitSystem>, itemID: ItemID) -> ref<DelayedEquipCallback> {
    let self = new DelayedEquipCallback();
    self.m_system = system;
    self.m_itemID = itemID;
    return self;
  }
}

class DelayedAttachCallback extends DelayCallback {
  private let m_transactionSystem: wref<TransactionSystem>;
  private let m_player: wref<GameObject>;
  private let m_slotID: TweakDBID;
  private let m_itemID: ItemID;

  public func Call() {
    this
      .m_transactionSystem
      .AddItemToSlot(this.m_player, this.m_slotID, this.m_itemID, true);
  }

  public static func Create(
    transactionSystem: wref<TransactionSystem>,
    player: wref<GameObject>,
    slotID: TweakDBID,
    itemID: ItemID
  ) -> ref<DelayedAttachCallback> {
    let self = new DelayedAttachCallback();
    self.m_transactionSystem = transactionSystem;
    self.m_player = player;
    self.m_slotID = slotID;
    self.m_itemID = itemID;
    return self;
  }
}

public class PaperdollHelper extends ScriptableSystem {
  private let m_puppet: wref<gamePuppet>;
  private let m_preview: wref<inkInventoryPuppetPreviewGameController>;

  public func AddPreview(preview: ref<inkInventoryPuppetPreviewGameController>) {
    this.m_preview = preview;
  }

  public func GetPreview() -> wref<inkInventoryPuppetPreviewGameController> {
    return this.m_preview;
  }

  public func AddPuppet(puppet: ref<gamePuppet>) {
    this.m_puppet = puppet;
  }

  public func GetPuppet() -> wref<gamePuppet> {
    return this.m_puppet;
  }

  public static func GetInstance(game: GameInstance) -> ref<PaperdollHelper> {
    return GameInstance
      .GetScriptableSystemsContainer(game)
      .Get(NameOf<PaperdollHelper>()) as PaperdollHelper;
  }
}

public class ItemSourceUpdated extends Event {
}

public class ViewManager extends ScriptableSystem {
  private persistent let m_state: ref<ViewState>;

  private func OnAttach() {
    if !IsDefined(this.m_state) {
      this.m_state = new ViewState();
      this.m_state.SetItemSource(WardrobeItemSource.InventoryAndStash);
    }
  }

  public func GetItemSource() -> WardrobeItemSource {
    return this.m_state.GetItemSource();
  }

  public func SetItemSource(source: WardrobeItemSource) {
    if NotEquals(this.m_state.GetItemSource(), source) {
      this.m_state.SetItemSource(source);
      this.TriggerItemSourceEvent();
    }
  }

  public func IsCollapsed(slotID: TweakDBID) -> Bool {
    return this.m_state.IsCollapsed(slotID);
  }

  public func SetCollapsed(slotID: TweakDBID, state: Bool) {
    this.m_state.SetCollapsed(slotID, state);
  }

  public func SetCollapsed(state: Bool) {
    if state {
      let outfitSystem = OutfitSystem.GetInstance(this.GetGameInstance());
      this.m_state.SetCollapsed(outfitSystem.GetOutfitSlots());
    } else {
      this.m_state.SetCollapsed([]);
    }
  }

  public func ToggleCollapsed(slotID: TweakDBID) {
    this.m_state.ToggleCollapsed(slotID);
  }

  public func ToggleCollapsed() {
    let outfitSystem = OutfitSystem.GetInstance(this.GetGameInstance());
    let outfitSlots = outfitSystem.GetOutfitSlots();
    let collapsedSlots = this.m_state.GetCollapsed();
    this.SetCollapsed(ArraySize(outfitSlots) != ArraySize(collapsedSlots));
  }

  private func TriggerItemSourceEvent() {
    GameInstance
      .GetUISystem(this.GetGameInstance())
      .QueueEvent(new ItemSourceUpdated());
  }

  public static func GetInstance(game: GameInstance) -> ref<ViewManager> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(NameOf<ViewManager>()) as ViewManager;
  }
}

enum WardrobeItemSource {
  WardrobeStore = 0,
  InventoryAndStash = 1,
  InventoryOnly = 2,
}

class ViewState {
  private persistent let m_itemSource: WardrobeItemSource;
  private persistent let m_collapsedSlots: array<TweakDBID>;

  public func GetItemSource() -> WardrobeItemSource {
    return this.m_itemSource;
  }

  public func SetItemSource(source: WardrobeItemSource) {
    this.m_itemSource = source;
  }

  public func GetCollapsed() -> array<TweakDBID> {
    return this.m_collapsedSlots;
  }

  public func IsCollapsed(slotID: TweakDBID) -> Bool {
    return ArrayContains(this.m_collapsedSlots, slotID);
  }

  public func SetCollapsed(slotID: TweakDBID, state: Bool) {
    if state {
      if !ArrayContains(this.m_collapsedSlots, slotID) {
        ArrayPush(this.m_collapsedSlots, slotID);
      }
    } else {
      ArrayRemove(this.m_collapsedSlots, slotID);
    }
  }

  public func ToggleCollapsed(slotID: TweakDBID) {
    this.SetCollapsed(slotID, !ArrayContains(this.m_collapsedSlots, slotID));
  }

  public func SetCollapsed(slots: array<TweakDBID>) {
    this.m_collapsedSlots = slots;
  }
}

public class ItemVisualGroup {
  public let entityName: CName;
  public let appearanceName: CName;
  public let hasEquipped: Bool;
  public let index: Int32;
  public let next: ref<ItemVisualGroup>;

  public static func Key(entityName: CName, appearanceName: CName) -> Uint64 {
    return NameToHash(entityName) ^ NameToHash(appearanceName) * 31ul;
  }

  public static func Find(groups: ref<inkHashMap>, entityName: CName, appearanceName: CName) -> ref<ItemVisualGroup> {
    let head = groups.Get(ItemVisualGroup.Key(entityName, appearanceName)) as ItemVisualGroup;
    while IsDefined(head) {
      if Equals(head.entityName, entityName)
        && Equals(head.appearanceName, appearanceName) {
        return head;
      }
      head = head.next;
    }
    return null;
  }

  public static func Add(groups: ref<inkHashMap>, entry: ref<ItemVisualGroup>) {
    let key = ItemVisualGroup.Key(entry.entityName, entry.appearanceName);
    let head = groups.Get(key) as ItemVisualGroup;
    if !IsDefined(head) {
      groups.Insert(key, entry);
      return;
    }
    while IsDefined(head.next) {
      head = head.next;
    }
    head.next = entry;
  }
}

public class WardrobeCache extends ScriptableSystem {
  private let m_player: wref<GameObject>;
  private let m_inventoryHelper: wref<InventoryHelper>;
  private let m_outfitSystem: wref<OutfitSystem>;
  private let m_itemsManager: wref<UIInventoryItemsManager>;
  private let m_slots: array<ref<InventoryGridSlotData>>;
  private let m_items: array<InventoryItemData>;
  private let m_job: ref<WardrobeCacheBuildJob>;
  private let m_isBuilding: Bool;
  private let m_isReady: Bool;
  private let m_itemCount: Int32;
  private let m_builtSource: WardrobeItemSource;

  private func OnPlayerAttach(request: ref<PlayerAttachRequest>) {
    this.Initialize();
  }

  private func Initialize() -> Bool {
    let game = this.GetGameInstance();
    if !IsDefined(this.m_player) {
      this.m_player = GameInstance.GetPlayerSystem(game).GetLocalPlayerMainGameObject();
    }
    if !IsDefined(this.m_inventoryHelper) {
      this.m_inventoryHelper = InventoryHelper.GetInstance(game);
    }
    if !IsDefined(this.m_outfitSystem) {
      this.m_outfitSystem = OutfitSystem.GetInstance(game);
    }
    if !IsDefined(this.m_itemsManager) {
      this.m_itemsManager = UIInventoryScriptableSystem.GetInstance(game).GetInventoryItemsManager();
    }
    return IsDefined(this.m_player) && IsDefined(this.m_itemsManager);
  }

  public func Invalidate() {
    this.m_isBuilding = false;
    this.m_isReady = false;
    this.m_job = null;
  }

  public func IsReady() -> Bool {
    if !this.m_isReady {
      return false;
    }
    if NotEquals(this.GetCurrentSource(), this.m_builtSource) {
      return false;
    }
    return true;
  }

  private func GetCurrentSource() -> WardrobeItemSource {
    return ViewManager.GetInstance(this.GetGameInstance()).GetItemSource();
  }

  public func StartBuild(opt excludes: array<ItemModParams>) {
    if !this.Initialize() {
      return;
    }
    if (this.m_isReady || this.m_isBuilding) && ArraySize(excludes) == 0 {
      return;
    }
    this.m_isBuilding = true;
    this.m_isReady = false;
    this.m_itemCount = 0;
    ArrayClear(this.m_slots);
    ArrayClear(this.m_items);
    for slotID in this.m_outfitSystem.GetOutfitSlots() {
      let uiSlotData = new InventoryGridSlotData();
      uiSlotData.ItemData.SlotID = slotID;
      uiSlotData.ItemData.CategoryName = this.m_outfitSystem.GetSlotName(slotID);
      ArrayPush(this.m_slots, uiSlotData);
    }
    this.m_items = this.m_inventoryHelper.GetAvailableItems(excludes);
    this.m_builtSource = this.GetCurrentSource();
    let count = ArraySize(this.m_items);
    if count == 0 {
      this.m_isBuilding = false;
      this.m_isReady = true;
      this.m_job = null;
      return;
    }
    this.m_job = WardrobeCacheBuildJob
      .Create(
        this,
        this.m_player,
        this.m_itemsManager,
        this.m_outfitSystem,
        this.m_slots,
        this.m_items,
        count
      );
    let queue = JobQueue.Create();
    queue.DispatchJob(this.m_job, count);
  }

  protected func MergeVisualGroups(items: array<InventoryItemData>) -> array<InventoryItemData> {
    let merged: array<InventoryItemData>;
    let groups = new inkHashMap();
    for itemData in items {
      let record = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(itemData.ID));
      if IsDefined(record) {
        let entityName = record.EntityName();
        let appearanceName = record.AppearanceName();
        let isEquipped = this.m_outfitSystem.IsEquipped(itemData.ID);
        let slot = ItemVisualGroup.Find(groups, entityName, appearanceName);
        if IsDefined(slot) {
          if isEquipped && !slot.hasEquipped {
            slot.hasEquipped = true;
            merged[slot.index] = itemData;
          }
        } else {
          let entry = new ItemVisualGroup();
          entry.entityName = entityName;
          entry.appearanceName = appearanceName;
          entry.hasEquipped = isEquipped;
          entry.index = ArraySize(merged);
          ItemVisualGroup.Add(groups, entry);
          ArrayPush(merged, itemData);
        }
      }
    }
    return merged;
  }

  public func FinishBuild(job: ref<WardrobeCacheBuildJob>) {
    if !IsDefined(job) || NotEquals(job, this.m_job) {
      return;
    }
    let results = job.GetResults();
    let items = job.GetItems();
    let count = ArraySize(results);
    let i = 0;
    while i < count {
      let entry = results[i];
      if IsDefined(entry) && IsDefined(entry.Parent) {
        if i < ArraySize(items) {
          entry.IsEquipped = this.m_outfitSystem.IsEquipped(items[i].ID);
        }
        entry.Parent.AddItem(entry);
        this.m_itemCount += 1;
      }
      i += 1;
    }
    for slot in this.m_slots {
      slot.UpdateActiveItem();
    }
    this.m_job = null;
    this.m_isBuilding = false;
    this.m_isReady = true;
  }

  public func IsBuilding() -> Bool {
    return this.m_isBuilding;
  }

  public func GetSlots() -> array<ref<InventoryGridSlotData>> {
    return this.m_slots;
  }

  public func FindSlot(slotID: TweakDBID) -> ref<InventoryGridSlotData> {
    for slot in this.m_slots {
      if Equals(slot.ItemData.SlotID, slotID) {
        return slot;
      }
    }
    return null;
  }

  public func GetItemCount() -> Int32 {
    return this.m_itemCount;
  }

  public static func GetInstance(game: GameInstance) -> ref<WardrobeCache> {
    return GameInstance
      .GetScriptableSystemsContainer(game)
      .Get(NameOf<WardrobeCache>()) as WardrobeCache;
  }
}

public class WardrobeCacheBuildJob {
  private let m_cache: wref<WardrobeCache>;
  private let m_player: wref<GameObject>;
  private let m_manager: wref<UIInventoryItemsManager>;
  private let m_outfitSystem: wref<OutfitSystem>;
  private let m_items: array<InventoryItemData>;
  private let m_slots: array<ref<InventoryGridSlotData>>;
  private let m_results: array<ref<InventoryGridItemData>>;

  public func Handle(start: Int32, end: Int32) {
    let i = start;
    let count = ArraySize(this.m_items);
    while i < end && i < count {
      this.m_results[i] = this.BuildEntry(this.m_items[i]);
      i += 1;
    }
  }

  private func BuildEntry(itemData: InventoryItemData) -> ref<InventoryGridItemData> {
    let record = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(itemData.ID));
    if !IsDefined(record) {
      return null;
    }
    let slotID = this.m_outfitSystem.GetItemSlot(itemData.ID);
    let slot = this.FindSlot(slotID);
    if !IsDefined(slot) {
      return null;
    }
    let entry = new InventoryGridItemData();
    entry.Item = UIInventoryItem.Make(this.m_player, slotID, itemData, this.m_manager);
    entry.Parent = slot;
    entry.SourceItemID = itemData.ID;
    entry.SortKey = NameToString(record.AppearanceName());
    return entry;
  }

  private func FindSlot(slotID: TweakDBID) -> ref<InventoryGridSlotData> {
    for slot in this.m_slots {
      if Equals(slot.ItemData.SlotID, slotID) {
        return slot;
      }
    }
    return null;
  }

  public func GetResults() -> array<ref<InventoryGridItemData>> {
    return this.m_results;
  }

  public func GetItems() -> array<InventoryItemData> {
    return this.m_items;
  }

  public func Finish() {
    if IsDefined(this.m_cache) {
      this.m_cache.FinishBuild(this);
    }
  }

  public static func Create(
    cache: ref<WardrobeCache>,
    player: wref<GameObject>,
    manager: wref<UIInventoryItemsManager>,
    outfitSystem: wref<OutfitSystem>,
    slots: array<ref<InventoryGridSlotData>>,
    items: array<InventoryItemData>,
    count: Int32
  ) -> ref<WardrobeCacheBuildJob> {
    let job = new WardrobeCacheBuildJob();
    job.m_cache = cache;
    job.m_player = player;
    job.m_manager = manager;
    job.m_outfitSystem = outfitSystem;
    job.m_slots = slots;
    job.m_items = items;
    ArrayResize(job.m_results, count);
    return job;
  }
}

class ItemRecordCacheEntry {
  public let iconName: String;
}

@addField(UIInventoryItemsManager)
private let m_itemRecordCache: ref<inkHashMap>;

@addField(UIInventoryItemsManager)
private let m_itemRecordLock: RWLock;

@addField(UIInventoryItemsManager)
private let m_outfitSystem: wref<OutfitSystem>;

@wrapMethod(UIInventoryItemsManager)
public final static func Make(
  player: wref<PlayerPuppet>,
  transactionSystem: ref<TransactionSystem>,
  uiScriptableSystem: wref<UIScriptableSystem>
) -> ref<UIInventoryItemsManager> {
  let instance = wrappedMethod(player, transactionSystem, uiScriptableSystem);
  instance.m_outfitSystem = OutfitSystem.GetInstance(player.GetGame());
  instance.m_itemRecordCache = new inkHashMap();
  return instance;
}

@addMethod(UIInventoryItemsManager)
public final func IsItemEquippedInSlot(itemID: ItemID, slotID: TweakDBID) -> Bool {
  return this.m_outfitSystem.IsActive() ? this.m_outfitSystem.IsEquipped(itemID) : this.IsItemEquipped(itemID);
}

@wrapMethod(UIInventoryItemsManager)
public final func IsItemTransmog(itemID: ItemID) -> Bool {
  return this.m_outfitSystem.IsActive() && this.m_outfitSystem.IsEquipped(itemID);
}

@wrapMethod(UIInventoryItemsManager)
public final static func ResolveItemIconName(
  itemTweakID: TweakDBID,
  itemRecord: wref<Item_Record>,
  manager: wref<UIInventoryItemsManager>
) -> String {
  if !IsDefined(manager) {
    return wrappedMethod(itemTweakID, itemRecord, manager);
  }
  let key = TDBID.ToNumber(itemTweakID);
  RWLock.AcquireShared(manager.m_itemRecordLock);
  let cached = manager.m_itemRecordCache.Get(key) as ItemRecordCacheEntry;
  RWLock.ReleaseShared(manager.m_itemRecordLock);
  if IsDefined(cached) {
    return cached.iconName;
  }
  let entry = new ItemRecordCacheEntry();
  entry.iconName = wrappedMethod(itemTweakID, itemRecord, manager);
  RWLock.Acquire(manager.m_itemRecordLock);
  manager.m_itemRecordCache.Insert(key, entry);
  RWLock.Release(manager.m_itemRecordLock);
  return entry.iconName;
}

struct RecordSlotMapping {
  public let slotID: TweakDBID;
  public let recordIDs: array<TweakDBID>;
}

struct EntityNameSlotMapping {
  public let slotID: TweakDBID;
  public let entityName: CName;
}

struct AppearanceNameSlotMapping {
  public let slotID: TweakDBID;
  public let appearanceTokens: array<String>;
}

struct AppearanceTokenSlotMapping {
  public let slotID: TweakDBID;
  public let token: String;
  public let length: Int32;
}

struct EquipmentAreaSlotMapping {
  public let slotID: TweakDBID;
  public let equipmentAreas: array<TweakDBID>;
}

struct PriceModifierSlotMapping {
  public let slotID: TweakDBID;
  public let priceModifiers: array<TweakDBID>;
}

struct SlotMappingMatch {
  public let slotID: TweakDBID;
  public let score: Int32;
}

class OutfitSlotMatcher {
  private let m_recordMappings: array<RecordSlotMapping>;
  private let m_entityMappings: array<EntityNameSlotMapping>;
  private let m_appearanceTokens: array<AppearanceTokenSlotMapping>;
  private let m_equipmentMappings: array<EquipmentAreaSlotMapping>;
  private let m_priceMappings: array<PriceModifierSlotMapping>;
  private let m_ignoredEntities: array<CName>;

  public func MapRecords(mappings: array<RecordSlotMapping>) {
    this.m_recordMappings = mappings;
  }

  public func MapEntities(mappings: array<EntityNameSlotMapping>) {
    this.m_entityMappings = mappings;
  }

  public func MapAppearances(mappings: array<AppearanceNameSlotMapping>) {
    ArrayClear(this.m_appearanceTokens);
    for mapping in mappings {
      for token in mapping.appearanceTokens {
        ArrayPush(
          this.m_appearanceTokens,
          AppearanceTokenSlotMapping(mapping.slotID, token, StrLen(token))
        );
      }
    }
  }

  public func MapEquipmentAreas(mappings: array<EquipmentAreaSlotMapping>) {
    this.m_equipmentMappings = mappings;
  }

  public func MapPrices(mappings: array<PriceModifierSlotMapping>) {
    this.m_priceMappings = mappings;
  }

  public func IgnoreEntities(ignores: array<CName>) {
    this.m_ignoredEntities = ignores;
  }

  public func Match(item: ref<Clothing_Record>) -> TweakDBID {
    let appearanceName = item.AppearanceName();
    if Equals(appearanceName, n"") {
      return TDBID.None();
    }
    let entityName = item.EntityName();
    if ArrayContains(this.m_ignoredEntities, entityName) {
      return TDBID.None();
    }
    let recordID = item.GetID();
    for mapping in this.m_recordMappings {
      if ArrayContains(mapping.recordIDs, recordID) {
        return mapping.slotID;
      }
    }
    if ArraySize(this.m_appearanceTokens) > 0 {
      let appearanceNameStr = NameToString(appearanceName);
      for mapping in this.m_appearanceTokens {
        if Equals(appearanceNameStr, mapping.token) {
          return mapping.slotID;
        }
      }
      let match: SlotMappingMatch;
      for mapping in this.m_appearanceTokens {
        if mapping.length
          > match.score
          && StrFindFirst(appearanceNameStr, mapping.token) >= 0 {
          match.score = mapping.length;
          match.slotID = mapping.slotID;
        }
      }
      if match.score > 0 {
        return match.slotID;
      }
    }
    if ArraySize(this.m_priceMappings) > 0 {
      let priceModifiers = TweakDBInterface.GetForeignKeyArray(recordID + t".buyPrice");
      for mapping in this.m_priceMappings {
        for priceModifier in mapping.priceModifiers {
          if ArrayContains(priceModifiers, priceModifier) {
            return mapping.slotID;
          }
        }
      }
    }
    if ArraySize(this.m_equipmentMappings) > 0 {
      let equipmentArea = item.EquipArea().GetID();
      for mapping in this.m_equipmentMappings {
        if ArrayContains(mapping.equipmentAreas, equipmentArea) {
          return mapping.slotID;
        }
      }
    }
    for mapping in this.m_entityMappings {
      if Equals(entityName, mapping.entityName) {
        return mapping.slotID;
      }
    }
    return TDBID.None();
  }

  public static func Create() -> ref<OutfitSlotMatcher> {
    return new OutfitSlotMatcher();
  }
}

class OutfitTweakHelper {
  public static func PrepareCustomSlotMatcher() -> ref<OutfitSlotMatcher> {
    let slotMatcher = OutfitSlotMatcher.Create();
    slotMatcher
      .IgnoreEntities(
        [
          n"player_head_item",
          n"player_face_item",
          n"player_inner_torso_item",
          n"player_outer_torso_item",
          n"player_legs_item",
          n"player_feet_item",
          n"player_outfit_item"
        ]
      );
    slotMatcher
      .MapPrices(
        [
          PriceModifierSlotMapping(t"OutfitSlots.Glasses", [t"Price.Glasses", t"Price.Visor"]),
          PriceModifierSlotMapping(t"OutfitSlots.Wreath", [t"Price.TechFaceClothing"]),
          PriceModifierSlotMapping(t"OutfitSlots.LegsOuter", [t"Price.Skirt"])
        ]
      );
    slotMatcher
      .MapEquipmentAreas(
        [
          EquipmentAreaSlotMapping(t"OutfitSlots.Head", [t"EquipmentArea.HeadArmor"]),
          EquipmentAreaSlotMapping(t"OutfitSlots.Mask", [t"EquipmentArea.FaceArmor"]),
          EquipmentAreaSlotMapping(t"OutfitSlots.TorsoInner", [t"EquipmentArea.InnerChest"]),
          EquipmentAreaSlotMapping(t"OutfitSlots.TorsoOuter", [t"EquipmentArea.ChestArmor"]),
          EquipmentAreaSlotMapping(t"OutfitSlots.LegsMiddle", [t"EquipmentArea.LegArmor"]),
          EquipmentAreaSlotMapping(t"OutfitSlots.Feet", [t"EquipmentArea.Feet"]),
          EquipmentAreaSlotMapping(t"OutfitSlots.BodyOuter", [t"EquipmentArea.Outfit"])
        ]
      );
    return slotMatcher;
  }

  public static func PrepareOriginalSlotMatcher() -> ref<OutfitSlotMatcher> {
    let slotMatcher = OutfitSlotMatcher.Create();
    slotMatcher
      .MapEntities(
        [
          EntityNameSlotMapping(t"OutfitSlots.Head", n"player_head_item"),
          EntityNameSlotMapping(t"OutfitSlots.Mask", n"player_face_item"),
          EntityNameSlotMapping(t"OutfitSlots.TorsoInner", n"player_inner_torso_item"),
          EntityNameSlotMapping(t"OutfitSlots.TorsoOuter", n"player_outer_torso_item"),
          EntityNameSlotMapping(t"OutfitSlots.LegsMiddle", n"player_legs_item"),
          EntityNameSlotMapping(t"OutfitSlots.Feet", n"player_feet_item"),
          EntityNameSlotMapping(t"OutfitSlots.BodyMiddle", n"player_outfit_item"),
          EntityNameSlotMapping(t"OutfitSlots.BodyMiddle", n"player_outfit_item_ep1")
        ]
      );
    slotMatcher
      .MapAppearances(
        [
          AppearanceNameSlotMapping(t"OutfitSlots.Glasses", ["f1_tech_01_"]),
          AppearanceNameSlotMapping(t"OutfitSlots.Wreath", ["f1_tech_02_"]),
          AppearanceNameSlotMapping(t"OutfitSlots.Balaclava", ["h1_balaclava_"]),
          AppearanceNameSlotMapping(
            t"OutfitSlots.TorsoUnder",
            [
              "t1_undershirt_02_",
              "t1_undershirt_03_",
              "t1_shirt_01_",
              "t1_shirt_02_"
            ]
          ),
          AppearanceNameSlotMapping(
            t"OutfitSlots.TorsoInner",
            [
              "t1_undershirt_01_",
              "t1_tshirt_",
              "t1_formal_",
              "set_01_fixer_01_t1_"
            ]
          ),
          AppearanceNameSlotMapping(t"OutfitSlots.TorsoInner", ["t2_dress_01_", "t2_jacket_16_"]),
          AppearanceNameSlotMapping(t"OutfitSlots.TorsoMiddle", ["t1_shirt_03_"]),
          AppearanceNameSlotMapping(
            t"OutfitSlots.TorsoMiddle",
            ["t2_dress_", "t2_shirt_", "t2_vest_", "t2_formal_"]
          ),
          AppearanceNameSlotMapping(
            t"OutfitSlots.TorsoAux",
            [
              "t2_vest_01_",
              "t2_vest_02_",
              "t2_vest_03_",
              "t2_vest_04_",
              "t2_vest_06_",
              "t2_vest_07_",
              "t2_vest_08_",
              "t2_vest_10_",
              "t2_vest_12_",
              "t2_vest_16_"
            ]
          ),
          AppearanceNameSlotMapping(
            t"OutfitSlots.LegsOuter",
            [
              "l1_shorts_03_",
              "l1_shorts_04_",
              "l1_shorts_05_",
              "set_01_fixer_01_l1_"
            ]
          ),
          AppearanceNameSlotMapping(
            t"OutfitSlots.LegsOuter",
            [
              "l1_pants_04_",
              "l1_pants_05_",
              "l1_pants_06_",
              "l1_pants_07_",
              "l1_pants_08_",
              "l1_pants_09_",
              "l1_pants_10_",
              "l1_pants_11_",
              "l1_pants_12_",
              "l1_pants_13_",
              "l1_pants_14_"
            ]
          ),
          AppearanceNameSlotMapping(t"OutfitSlots.BodyUnder", ["t1_jumpsuit_", "set_01_netrunner_01_t1_"]),
          AppearanceNameSlotMapping(t"OutfitSlots.BodyMiddle", ["t2_jumpsuit_"])
        ]
      );
    // "outfit_02_q114_cyberspace_"

    slotMatcher
      .MapPrices(
        [
          PriceModifierSlotMapping(t"OutfitSlots.Mask", [t"Price.Mask"]),
          PriceModifierSlotMapping(t"OutfitSlots.Glasses", [t"Price.Glasses", t"Price.Visor"]),
          PriceModifierSlotMapping(t"OutfitSlots.Wreath", [t"Price.TechFaceClothing"]),
          PriceModifierSlotMapping(t"OutfitSlots.LegsOuter", [t"Price.Skirt"])
        ]
      );
    slotMatcher
      .MapRecords(
        [
          RecordSlotMapping(
            t"OutfitSlots.Glasses",
            [t"Items.Media_01_Set_Tech", t"Items.Techie_01_Set_Tech"]
          ),
          RecordSlotMapping(t"OutfitSlots.TorsoUnder", [t"Items.Media_01_Set_Shirt"]),
          RecordSlotMapping(
            t"OutfitSlots.TorsoMiddle",
            [
              t"Items.Corporate_01_Set_FormalJacket",
              t"Items.Rockerboy_01_Set_Jacket"
            ]
          ),
          RecordSlotMapping(
            t"OutfitSlots.TorsoAux",
            [
              t"Items.Media_01_Set_Vest",
              t"Items.SQ021_Wraiths_Vest",
              t"Items.Techie_01_Set_Vest"
            ]
          ),
          RecordSlotMapping(
            t"OutfitSlots.LegsOuter",
            [
              t"Items.Cop_01_Set_Pants",
              t"Items.Media_01_Set_Pants",
              t"Items.Netrunner_01_Set_Pants",
              t"Items.Nomad_01_Set_Pants",
              t"Items.Q202_Epilogue_Pants",
              t"Items.Q203_Epilogue_Pants",
              t"Items.Q204_Epilogue_Pants",
              t"Items.Solo_01_Set_Pants",
              t"Items.Techie_01_Set_Pants"
            ]
          )
        ]
      );
    return slotMatcher;
  }

  public static func BuildOutfitSlotMap(out outfitSlots: array<ExtraSlotConfig>) -> ref<inkIntHashMap> {
    let outfitMap = new inkIntHashMap();
    let index = 0;
    for outfitSlot in outfitSlots {
      outfitMap.Insert(TDBID.ToNumber(outfitSlot.slotID), index);
      index = index + 1;
    }
    return outfitMap;
  }
}

class PatchCustomItems extends ScriptableTweak {
  protected func OnApply() -> Void {
    let batch = TweakDBManager.StartBatch();
    let outfitSlots = OutfitConfig.OutfitSlots();
    let outfitMap = OutfitTweakHelper.BuildOutfitSlotMap(outfitSlots);
    let slotMatcher = OutfitTweakHelper.PrepareCustomSlotMatcher();
    for record in TweakDBInterface.GetRecords(n"Clothing_Record") {
      let item = record as Clothing_Record;
      let placementSlots = TweakDBInterface.GetForeignKeyArray(item.GetID() + t".placementSlots");
      if ArraySize(placementSlots) == 1 {
        let outfitSlotID = slotMatcher.Match(item);
        if TDBID.IsValid(outfitSlotID) {
          let outfitHash = TDBID.ToNumber(outfitSlotID);
          if outfitMap.KeyExist(outfitHash) {
            let outfitIndex = outfitMap.Get(outfitHash);
            let outfitSlot = outfitSlots[outfitIndex];
            if !ArrayContains(placementSlots, outfitSlot.slotID) {
              ArrayPush(placementSlots, outfitSlot.slotID);
              batch.SetFlat(item.GetID() + t".placementSlots", placementSlots);
              batch.UpdateRecord(item.GetID());
            }
          }
        }
      }
    }
    batch.Commit();
    for record in TweakDBInterface.GetRecords(n"Clothing_Record") {
      let item = record as Clothing_Record;
      let placementSlots = TweakDBInterface.GetForeignKeyArray(item.GetID() + t".placementSlots");
      let garmentOffset = item.GarmentOffset();
      if (garmentOffset == 0 || DevMode()) && ArraySize(placementSlots) > 1 {
        let outfitSlotID = ArrayLast(placementSlots);
        if TDBID.IsValid(outfitSlotID) {
          let outfitHash = TDBID.ToNumber(outfitSlotID);
          if outfitMap.KeyExist(outfitHash) {
            let outfitIndex = outfitMap.Get(outfitHash);
            let outfitSlot = outfitSlots[outfitIndex];
            batch
              .SetFlat(item.GetID() + t".garmentOffset", outfitSlot.garmentOffset);
            batch.UpdateRecord(item.GetID());
          }
        }
      }
    }
    batch.Commit();
  }
}

class PatchOriginaltems extends ScriptableTweak {
  protected func OnApply() -> Void {
    let batch = TweakDBManager.StartBatch();
    let outfitSlots = OutfitConfig.OutfitSlots();
    let outfitMap = OutfitTweakHelper.BuildOutfitSlotMap(outfitSlots);
    let slotMatcher = OutfitTweakHelper.PrepareOriginalSlotMatcher();
    for record in TweakDBInterface.GetRecords(n"Clothing_Record") {
      let item = record as Clothing_Record;
      let placementSlots = TweakDBInterface.GetForeignKeyArray(item.GetID() + t".placementSlots");
      let garmentOffset = item.GarmentOffset();
      let outfitSlotID: TweakDBID;
      if ArraySize(placementSlots) == 1 || DevMode() {
        outfitSlotID = slotMatcher.Match(item);
      } else {
        outfitSlotID = ArrayLast(placementSlots);
      }
      if TDBID.IsValid(outfitSlotID) {
        let updated = false;
        let outfitHash = TDBID.ToNumber(outfitSlotID);
        if outfitMap.KeyExist(outfitHash) {
          let outfitIndex = outfitMap.Get(outfitHash);
          let outfitSlot = outfitSlots[outfitIndex];
          if NotEquals(ArrayLast(placementSlots), outfitSlot.slotID) {
            ArrayRemove(placementSlots, outfitSlot.slotID);
            ArrayPush(placementSlots, outfitSlot.slotID);
            if garmentOffset == 0 || DevMode() {
              garmentOffset = outfitSlot.garmentOffset;
            }
            updated = true;
          }
        }
        if updated {
          batch.SetFlat(item.GetID() + t".placementSlots", placementSlots);
          batch.SetFlat(item.GetID() + t".garmentOffset", garmentOffset);
          batch.UpdateRecord(item.GetID());
        }
      }
    }
    batch.Commit();
  }
}

class RegisterOutfitSlots extends ScriptableTweak {
  protected func OnApply() -> Void {
    let batch = TweakDBManager.StartBatch();
    let outfitSlots = OutfitConfig.OutfitSlots();
    for outfitSlot in outfitSlots {
      batch.CreateRecord(outfitSlot.slotID, n"AttachmentSlot_Record");
      batch
        .SetFlat(outfitSlot.slotID + t".localizedName", outfitSlot.displayName);
      if ArraySize(outfitSlot.relatedSlotIDs) > 0 {
        batch
          .SetFlat(outfitSlot.slotID + t".parentSlot", outfitSlot.relatedSlotIDs[0]);
      }
      if ArraySize(outfitSlot.dependencySlotIDs) > 0 {
        batch
          .SetFlat(outfitSlot.slotID + t".dependencySlots", outfitSlot.dependencySlotIDs);
      }
      batch.UpdateRecord(outfitSlot.slotID);
      batch.RegisterName(outfitSlot.slotName);
    }
    let playerEntityTemplates = [
      r"base\\characters\\entities\\player\\player_wa_fpp.ent",
      r"base\\characters\\entities\\player\\player_wa_tpp.ent",
      r"base\\characters\\entities\\player\\player_wa_tpp_cutscene.ent",
      r"base\\characters\\entities\\player\\player_wa_tpp_cutscene_no_impostor.ent",
      r"base\\characters\\entities\\player\\player_wa_tpp_reflexion.ent",
      r"base\\characters\\entities\\player\\player_ma_fpp.ent",
      r"base\\characters\\entities\\player\\player_ma_tpp.ent",
      r"base\\characters\\entities\\player\\player_ma_tpp_cutscene.ent",
      r"base\\characters\\entities\\player\\player_ma_tpp_cutscene_no_impostor.ent",
      r"base\\characters\\entities\\player\\player_ma_tpp_reflexion.ent"
    ];
    let playerDisplayName = GetLocalizedTextByKey(
      TweakDBInterface
        .GetLocKeyDefault(t"Character.Player_Puppet_Base.displayName")
    );
    for record in TweakDBInterface.GetRecords(n"Character_Record") {
      let character = record as Character_Record;
      if ArrayContains(playerEntityTemplates, character.EntityTemplatePath())
        || Equals(GetLocalizedTextByKey(character.DisplayName()), playerDisplayName) {
        let characterSlots = TweakDBInterface
          .GetForeignKeyArray(character.GetID() + t".attachmentSlots");
        if ArrayContains(characterSlots, t"AttachmentSlots.Chest") {
          for outfitSlot in outfitSlots {
            if !ArrayContains(characterSlots, outfitSlot.slotID) {
              ArrayPush(characterSlots, outfitSlot.slotID);
            }
          }
          batch.SetFlat(character.GetID() + t".attachmentSlots", characterSlots);
          batch.UpdateRecord(character.GetID());
        }
      }
    }
    batch.Commit();
  }
}

public class ArchivePopup {
  public static func Show(controller: ref<worlduiIGameController>) -> ref<inkGameNotificationToken> {
    return GenericMessageNotification
      .Show(
        controller,
        GetLocalizedText("LocKey#11447"),
        "Equipment-EX has detected an issue:\n"
          + "- archive/pc/mod/EquipmentEx.archive is missing\n\n"
          + "Possible solutions:\n"
          + "- Reinstall the mod from the original distribution\n"
          + "- If you installed it as REDmod, make sure mods are enabled\n",
        GenericMessageNotificationType.OK
      );
  }
}

class CollapseButtonClick extends Event {
  public let collapse: Bool;
  public let action: ref<inkActionName>;
}

class CollapseButton extends inkCustomController {
  protected let m_isFlipped: Bool;
  protected let m_isCollapse: Bool;
  protected let m_bg: wref<inkImage>;
  protected let m_frame: wref<inkImage>;
  protected let m_icon: wref<inkCompoundWidget>;

  protected cb func OnCreate() {
    let root = new inkCanvas();
    root.SetSize(110.0, 80.0);
    root.SetAnchorPoint(Vector2(0.5, 0.5));
    root.SetInteractive(true);
    let bg = new inkImage();
    bg.SetName(n"bg");
    bg.SetAnchor(inkEAnchor.Fill);
    bg.SetNineSliceScale(true);
    bg
      .SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    bg
      .SetStyle(r"base\\gameplay\\gui\\common\\components\\toggles_style.inkstyle");
    bg.BindProperty(n"tintColor", n"FilterButton.backgroundColor");
    bg.BindProperty(n"opacity", n"FilterButton.backgroundOpacity");
    bg.Reparent(root);
    let frame = new inkImage();
    frame.SetName(n"frame");
    frame.SetAnchor(inkEAnchor.Fill);
    frame.SetNineSliceScale(true);
    frame
      .SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    frame.SetTexturePart(n"tooltip_map_fg");
    frame
      .SetStyle(r"base\\gameplay\\gui\\common\\components\\toggles_style.inkstyle");
    frame.BindProperty(n"tintColor", n"FilterButton.frameColor");
    frame.BindProperty(n"opacity", n"FilterButton.frameOpacity");
    frame.Reparent(root);
    let icon = new inkVerticalPanel();
    icon.SetAnchor(inkEAnchor.Centered);
    icon.SetAnchorPoint(Vector2(0.5, 0.5));
    icon.Reparent(root);
    let arrowScale = 0.4;
    let arrowSize = Vector2(44.0 * arrowScale, 38.0 * arrowScale);
    let arrowUp = new inkImage();
    arrowUp.SetName(n"arrowUp");
    arrowUp.SetHAlign(inkEHorizontalAlign.Center);
    arrowUp
      .SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    arrowUp.SetTexturePart(n"arrow_rect_bg");
    arrowUp.SetSize(arrowSize);
    arrowUp
      .SetStyle(r"base\\gameplay\\gui\\common\\components\\toggles_style.inkstyle");
    arrowUp.BindProperty(n"tintColor", n"FilterButton.iconColor");
    arrowUp.Reparent(icon);
    let line = new inkRectangle();
    line.SetHAlign(inkEHorizontalAlign.Center);
    line.SetSize(Vector2(arrowSize.X + 12.0, 2.0));
    line
      .SetStyle(r"base\\gameplay\\gui\\common\\components\\toggles_style.inkstyle");
    line.BindProperty(n"tintColor", n"FilterButton.iconColor");
    line.Reparent(icon);
    let arrowDown = new inkImage();
    arrowDown.SetName(n"arrowDown");
    arrowDown.SetHAlign(inkEHorizontalAlign.Center);
    arrowDown
      .SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    arrowDown.SetTexturePart(n"arrow_down_bg");
    arrowDown.SetSize(arrowSize);
    arrowDown
      .SetStyle(r"base\\gameplay\\gui\\common\\components\\toggles_style.inkstyle");
    arrowDown.BindProperty(n"tintColor", n"FilterButton.iconColor");
    arrowDown.Reparent(icon);
    this.m_bg = bg;
    this.m_frame = frame;
    this.m_icon = icon;
    this.SetRootWidget(root);
    this.ApplyCollapseState();
    this.ApplyFlippedState();
  }

  protected cb func OnInitialize() {
    this.RegisterToCallback(n"OnClick", this, n"OnClick");
    this.RegisterToCallback(n"OnHoverOver", this, n"OnHoverOver");
    this.RegisterToCallback(n"OnHoverOut", this, n"OnHoverOut");
  }

  protected cb func OnClick(evt: ref<inkPointerEvent>) {
    this.TriggerClickEvent(evt.GetActionName());
  }

  protected cb func OnHoverOver(evt: ref<inkPointerEvent>) {
    this.GetRootWidget().SetState(n"Hover");
  }

  protected cb func OnHoverOut(evt: ref<inkPointerEvent>) {
    this.GetRootWidget().SetState(n"Default");
  }

  protected func ApplyCollapseState() {
    this
      .m_icon
      .SetChildOrder(this.m_isCollapse ? inkEChildOrder.Backward : inkEChildOrder.Forward);
    this
      .m_icon
      .SetChildMargin(
        this.m_isCollapse ? inkMargin(0.0, 3.0, 0.0, 3.0) : inkMargin(0.0, 3.0, 0.0, 3.0)
      );
  }

  protected func ApplyFlippedState() {
    this.m_bg.SetTexturePart(this.m_isFlipped ? n"cell_flip_bg" : n"cell_bg");
    this
      .m_frame
      .SetBrushMirrorType(
        this.m_isFlipped ? inkBrushMirrorType.Horizontal : inkBrushMirrorType.NoMirror
      );
  }

  protected func TriggerClickEvent(action: ref<inkActionName>) {
    let evt = new CollapseButtonClick();
    evt.collapse = this.m_isCollapse;
    evt.action = action;
    let uiSystem = GameInstance.GetUISystem(this.GetGame());
    uiSystem.QueueEvent(evt);
  }

  public func SetCollapse(isCollapse: Bool) {
    this.m_isCollapse = isCollapse;
    this.ApplyCollapseState();
  }

  public func SetFlipped(isFlipped: Bool) {
    this.m_isFlipped = isFlipped;
    this.ApplyFlippedState();
  }

  public static func Create() -> ref<CollapseButton> {
    let self = new CollapseButton();
    self.CreateInstance();
    return self;
  }

  func OnReparent(parent: ref<inkCompoundWidget>) {
  }
}

public class ConflictsPopup {
  public static func Show(controller: ref<inkGameController>) -> ref<inkGameNotificationToken> {
    let game = controller.GetPlayerControlledObject().GetGame();
    let conflicts: array<String>;
    CompatibilityManager.CheckConflicts(game, conflicts);
    let conflictStr: String;
    for conflict in conflicts {
      conflictStr += "- " + conflict + "\n";
    }
    let params = new inkTextParams();
    params.AddString("conflicts", conflictStr);
    return GenericMessageNotification
      .Show(
        controller,
        GetLocalizedText("LocKey#11447"),
        GetLocalizedTextByKey(n"UI-EquipmentEx-NotificationConflicts"),
        params,
        GenericMessageNotificationType.OK
      );
  }
}

class InventoryGridItemData extends VendorUIInventoryItemData {
  public let Parent: wref<InventoryGridSlotData>;
  public let SourceItemID: ItemID;
  public let SearchName: String;
  public let SortKey: String;
  public let IsEquipped: Bool;
  public let IsVisible: Bool;
}

class InventoryGridSlotData extends VendorUIInventoryItemData {
  public let Children: array<ref<InventoryGridItemData>>;
  public let ActiveItem: wref<InventoryGridItemData>;
  public let TotalItems: Int32;
  public let VisibleItems: Int32;
  public let IsCollapsed: Bool;

  protected func GetActiveItem() -> wref<InventoryGridItemData> {
    return this.ActiveItem;
  }

  public func UpdateActiveItem() {
    this.ActiveItem = null;
    for uiItem in this.Children {
      if uiItem.IsEquipped {
        this.ActiveItem = uiItem;
        return;
      }
    }
  }

  public func AddItem(entry: ref<InventoryGridItemData>) {
    let index = 0;
    while index
      < ArraySize(this.Children)
      && StrCmp(entry.SortKey, this.Children[index].SortKey) > 0 {
      index += 1;
    }
    ArrayInsert(this.Children, index, entry);
    if entry.IsEquipped {
      this.ItemData.ID = entry.Item.GetID();
      this.ItemData.Name = entry.Item.GetName();
      this.ItemData.IsEquipped = true;
    }
  }
}

class InventoryGridDataView extends BackpackDataView {
  private let m_filter: Bool;
  private let m_searchQuery: String;
  private let m_viewManager: wref<ViewManager>;
  private let m_slots: array<ref<InventoryGridSlotData>>;
  private let m_items: array<ref<InventoryGridItemData>>;

  public func SetViewManager(viewManager: wref<ViewManager>) {
    this.m_viewManager = viewManager;
  }

  public func SetCollapsed(state: Bool) {
    this.m_viewManager.SetCollapsed(state);
  }

  public func ToggleCollapsed() {
    this.m_viewManager.ToggleCollapsed();
  }

  public func ToggleCollapsed(slotID: TweakDBID) {
    this.m_viewManager.ToggleCollapsed(slotID);
  }

  public func SetSearchQuery(searchQuery: String) {
    this.m_searchQuery = UTF8StrLower(searchQuery);
  }

  public func GetSearchQuery() -> String {
    return this.m_searchQuery;
  }

  public func SetSlots(slots: array<ref<InventoryGridSlotData>>) {
    this.m_slots = slots;
    ArrayClear(this.m_items);
    for uiSlot in this.m_slots {
      for uiItem in uiSlot.Children {
        ArrayPush(this.m_items, uiItem);
      }
    }
  }

  public func UpdateView() {
    this.DisableSorting();
    this.m_filter = true;
    this.Filter();
    this.m_filter = false;
    this.Filter();
  }

  public func FilterItem(data: ref<IScriptable>) -> Bool {
    let uiItem = data as InventoryGridItemData;
    if IsDefined(uiItem) {
      if this.m_filter {
        uiItem.IsVisible = this.IsItemVisible(uiItem);
      }
      return uiItem.IsVisible && !uiItem.Parent.IsCollapsed;
    }
    let uiSlot = data as InventoryGridSlotData;
    if IsDefined(uiSlot) {
      if this.m_filter {
        uiSlot.IsCollapsed = this.m_viewManager.IsCollapsed(uiSlot.ItemData.SlotID);
      } else {
        uiSlot.TotalItems = ArraySize(uiSlot.Children);
        uiSlot.VisibleItems = 0;
        for uiChildData in uiSlot.Children {
          if uiChildData.IsVisible {
            uiSlot.VisibleItems += 1;
          }
        }
      }
      return uiSlot.VisibleItems > 0;
    }
    return false;
  }

  public func RefreshVisibility() {
    let filterClothes = Equals(this.m_itemFilterType, ItemFilterCategory.Clothes);
    let hasQuery = NotEquals(this.m_searchQuery, "");
    for uiSlot in this.m_slots {
      uiSlot.IsCollapsed = this.m_viewManager.IsCollapsed(uiSlot.ItemData.SlotID);
      uiSlot.TotalItems = ArraySize(uiSlot.Children);
      uiSlot.VisibleItems = 0;
      for uiItem in uiSlot.Children {
        uiItem.IsVisible = !filterClothes || uiItem.IsEquipped;
        if uiItem.IsVisible && hasQuery {
          uiItem.IsVisible = StrContains(this.GetSearchName(uiItem), this.m_searchQuery);
        }
        if uiItem.IsVisible {
          uiSlot.VisibleItems += 1;
        }
      }
    }
  }

  public func RefreshItem(uiItem: ref<InventoryGridItemData>) {
    if !IsDefined(uiItem) {
      return;
    }
    let uiSlot = uiItem.Parent;
    if !IsDefined(uiSlot) {
      return;
    }
    let wasVisible = uiItem.IsVisible;
    uiItem.IsVisible = this.IsItemVisible(uiItem);
    if NotEquals(wasVisible, uiItem.IsVisible) {
      uiSlot.VisibleItems += (uiItem.IsVisible ? 1 : -1);
    }
  }

  private func IsItemVisible(uiItem: ref<InventoryGridItemData>) -> Bool {
    if Equals(this.m_itemFilterType, ItemFilterCategory.Clothes)
      && !uiItem.IsEquipped {
      return false;
    }
    if NotEquals(this.m_searchQuery, "")
      && !StrContains(this.GetSearchName(uiItem), this.m_searchQuery) {
      return false;
    }
    return true;
  }

  private func GetSearchName(uiItem: ref<InventoryGridItemData>) -> String {
    if Equals(uiItem.SearchName, "") {
      uiItem.SearchName = UTF8StrLower(GetLocalizedText(uiItem.Item.m_data.Name));
    }
    return uiItem.SearchName;
  }
}

class InventoryGridTemplateClassifier extends inkVirtualItemTemplateClassifier {
  public func ClassifyItem(data: Variant) -> Uint32 {
    return IsDefined(FromVariant<ref<IScriptable>>(data) as InventoryGridSlotData) ? 1u : 0u;
  }
}

class InventoryGridItemController extends VendorItemVirtualController {
  protected cb func OnOutfitUpdated(evt: ref<OutfitUpdated>) {
    this.UpdateEquippedState();
  }

  protected cb func OnOutfitPartUpdated(evt: ref<OutfitPartUpdated>) {
    this.UpdateEquippedState();
  }

  protected func UpdateEquippedState() {
    this
      .m_itemViewController
      .NewUpdateEquipped(this.m_itemViewController.m_uiInventoryItem);
    this
      .m_itemViewController
      .NewUpdateLocked(this.m_itemViewController.m_uiInventoryItem);
  }
}

class InventoryGridSlotClick extends Event {
  public let slot: ref<InventoryGridSlotData>;
  public let action: ref<inkActionName>;
}

class InventoryGridSlotHoverOver extends Event {
  public let slot: ref<InventoryGridSlotData>;
}

class InventoryGridSlotHoverOut extends Event {
  public let slot: ref<InventoryGridSlotData>;
}

class InventoryGridSlotController extends inkVirtualCompoundItemController {
  private let m_uiSlot: ref<InventoryGridSlotData>;
  private let m_root: wref<inkCompoundWidget>;
  private let m_arrow: wref<inkImage>;
  private let m_slotName: wref<inkText>;
  private let m_itemName: wref<inkText>;
  private let m_itemCount: wref<inkText>;
  private let m_isToggled: Bool;
  private let m_isHovered: Bool;

  protected cb func OnInitialize() {
    this.m_root = this.GetRootCompoundWidget();
    let content = new inkVerticalPanel();
    content.SetName(n"content");
    content.SetHAlign(inkEHorizontalAlign.Left);
    content.SetVAlign(inkEVerticalAlign.Center);
    content.SetAnchor(inkEAnchor.CenterLeft);
    content.SetAnchorPoint(0.0, 0.5);
    content.SetMargin(inkMargin(28.0, 0.0, 0.0, 4.0));
    content.Reparent(this.m_root);
    let slotName = new inkText();
    slotName.SetName(n"slot_name");
    slotName
      .SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    slotName.SetLetterCase(textLetterCase.UpperCase);
    slotName.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    slotName.BindProperty(n"tintColor", n"MainColors.Red");
    slotName.BindProperty(n"fontWeight", n"MainColors.BodyFontWeight");
    slotName.BindProperty(n"fontSize", n"MainColors.ReadableFontSize");
    slotName.SetFitToContent(true);
    slotName.Reparent(content);
    let itemName = new inkText();
    itemName.SetName(n"item_name");
    itemName
      .SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    itemName.SetLetterCase(textLetterCase.UpperCase);
    itemName.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    itemName.BindProperty(n"tintColor", n"MainColors.Blue");
    itemName.BindProperty(n"fontSize", n"MainColors.ReadableXSmall");
    itemName.SetFitToContent(true);
    itemName.Reparent(content);
    let itemCount = new inkText();
    itemCount.SetName(n"item_count");
    itemCount
      .SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    itemCount.SetLetterCase(textLetterCase.UpperCase);
    itemCount.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    itemCount.BindProperty(n"tintColor", n"MainColors.Grey");
    itemCount.BindProperty(n"fontSize", n"MainColors.ReadableXSmall");
    itemCount.SetFitToContent(true);
    itemCount.Reparent(content);
    let panel = new inkCanvas();
    panel.SetName(n"panel");
    panel.SetAnchor(inkEAnchor.Fill);
    panel.SetMargin(inkMargin(0.0, 2.0, 0.0, 8.0));
    panel.Reparent(this.m_root);
    let bg1 = new inkImage();
    bg1.SetName(n"bg1");
    bg1.SetAnchor(inkEAnchor.Fill);
    bg1.SetAnchorPoint(Vector2(0.5, 0.5));
    bg1.SetNineSliceScale(true);
    bg1
      .SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    bg1.SetTexturePart(n"item_bg");
    bg1
      .SetStyle(r"base\\gameplay\\gui\\common\\components\\slots_style.inkstyle");
    bg1.BindProperty(n"tintColor", n"ItemDisplay.background");
    bg1.BindProperty(n"opacity", n"ItemDisplay.backgroundOpacity");
    bg1.Reparent(panel);
    let bg2 = new inkImage();
    bg2.SetName(n"bg2");
    bg2.SetAnchor(inkEAnchor.Fill);
    bg2.SetAnchorPoint(Vector2(0.5, 0.5));
    bg2.SetNineSliceScale(true);
    bg2.SetNineSliceGrid(inkMargin(0.0, 0.0, 20.0, 0.0));
    bg2
      .SetAtlasResource(r"base\\gameplay\\gui\\fullscreen\\inventory\\atlas_inventory.inkatlas");
    bg2.SetTexturePart(n"texture_2slot_iconic");
    bg2.SetOpacity(0.03);
    bg2
      .SetStyle(r"base\\gameplay\\gui\\common\\components\\slots_style.inkstyle");
    bg2.BindProperty(n"tintColor", n"ItemDisplay.emptyLinesColor");
    bg2.Reparent(panel);
    let fg = new inkImage();
    fg.SetName(n"fg");
    fg.SetAnchor(inkEAnchor.Fill);
    fg.SetAnchorPoint(Vector2(0.5, 0.5));
    fg.SetNineSliceScale(true);
    fg
      .SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    fg.SetTexturePart(n"item_fg");
    fg
      .SetStyle(r"base\\gameplay\\gui\\common\\components\\slots_style.inkstyle");
    fg.BindProperty(n"tintColor", n"ItemDisplay.borderColor");
    fg.BindProperty(n"opacity", n"ItemDisplay.borderOpacity");
    fg.Reparent(panel);
    let arrow = new inkImage();
    arrow.SetName(n"arrow");
    arrow.SetAnchor(inkEAnchor.CenterRight);
    arrow.SetAnchorPoint(Vector2(1.0, 0.5));
    arrow.SetMargin(inkMargin(0.0, 0.0, 40.0, 0.0));
    arrow.SetFitToContent(true);
    arrow
      .SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    arrow.SetTexturePart(n"arrow_right_bg");
    arrow
      .SetStyle(r"base\\gameplay\\gui\\common\\components\\slots_style.inkstyle");
    arrow.BindProperty(n"tintColor", n"ItemDisplay.borderColor");
    arrow.BindProperty(n"opacity", n"ItemDisplay.borderOpacity");
    arrow.Reparent(panel);
    this.m_arrow = arrow;
    this.m_slotName = slotName;
    this.m_itemName = itemName;
    this.m_itemCount = itemCount;
    this.RegisterToCallback(n"OnClick", this, n"OnClick");
    this.RegisterToCallback(n"OnEnter", this, n"OnHoverOver");
    this.RegisterToCallback(n"OnLeave", this, n"OnHoverOut");
  }

  protected cb func OnDataChanged(value: Variant) {
    this.m_uiSlot = FromVariant<ref<IScriptable>>(value) as InventoryGridSlotData;
    this.UpdateSlotInfo();
    this.UpdateActiveItem();
    this.UpdateState();
  }

  protected cb func OnOutfitUpdated(evt: ref<OutfitUpdated>) {
    this.UpdateActiveItem();
  }

  protected cb func OnOutfitPartUpdated(evt: ref<OutfitPartUpdated>) {
    if IsDefined(this.m_uiSlot)
      && Equals(this.m_uiSlot.ItemData.SlotID, evt.slotID) {
      for child in this.m_uiSlot.Children {
        if Equals(child.SourceItemID, evt.itemID) {
          child.IsEquipped = evt.isEquipped;
          break;
        }
      }
      this.m_uiSlot.UpdateActiveItem();
      this.UpdateActiveItem();
    }
  }

  protected cb func OnClick(evt: ref<inkPointerEvent>) {
    this.TriggerClickEvent(evt.GetActionName());
  }

  protected cb func OnHoverOver(evt: ref<inkPointerEvent>) {
    this.UpdateState();
    this.TriggerHoverOverEvent();
  }

  protected cb func OnHoverOut(evt: ref<inkPointerEvent>) {
    this.UpdateState();
    this.TriggerHoverOutEvent();
  }

  protected func UpdateSlotInfo() {
    if !IsDefined(this.m_uiSlot) {
      return;
    }
    let slotName = this.m_uiSlot.ItemData.CategoryName;
    let itemCount = GetLocalizedText("LocKey#53719") + ": ";
    if this.m_uiSlot.TotalItems != this.m_uiSlot.VisibleItems {
      itemCount += ToString(this.m_uiSlot.VisibleItems) + " / ";
    }
    itemCount += ToString(this.m_uiSlot.TotalItems);
    this.m_slotName.SetText(slotName);
    this.m_itemCount.SetText(itemCount);
  }

  protected func UpdateActiveItem() {
    if !IsDefined(this.m_uiSlot) {
      return;
    }
    let uiItem = this.m_uiSlot.GetActiveItem();
    let itemName: String;
    let tint: CName;
    if IsDefined(uiItem) {
      itemName = uiItem.Item.GetName();
      tint = n"MainColors.Blue";
    } else {
      itemName = GetLocalizedTextByKey(n"UI-Labels-EmptySlot");
      tint = n"MainColors.Grey";
    }
    this.m_itemName.SetText(itemName);
    this.m_itemName.BindProperty(n"tintColor", tint);
  }

  protected func UpdateState() {
    if !IsDefined(this.m_uiSlot) {
      return;
    }
    let rotation = this.m_uiSlot.IsCollapsed ? 0.0 : 90.0;
    this.m_arrow.SetRotation(rotation);
  }

  protected func TriggerClickEvent(action: ref<inkActionName>) {
    let evt = new InventoryGridSlotClick();
    evt.slot = this.m_uiSlot;
    evt.action = action;
    this.QueueEvent(evt);
  }

  protected func TriggerHoverOverEvent() {
    let evt = new InventoryGridSlotHoverOver();
    evt.slot = this.m_uiSlot;
    this.QueueEvent(evt);
  }

  protected func TriggerHoverOutEvent() {
    let evt = new InventoryGridSlotHoverOut();
    evt.slot = this.m_uiSlot;
    this.QueueEvent(evt);
  }
}

class ItemSourceOptionChange extends Event {
  public let value: WardrobeItemSource;
}

class ItemSourceOptionController extends inkButtonController {
  private let m_value: WardrobeItemSource;
  private let m_root: wref<inkCompoundWidget>;
  private let m_label: wref<inkText>;
  private let m_checkbox: wref<inkWidget>;
  private let m_selection: wref<inkWidget>;
  private let m_disabled: Bool;
  private let m_hovered: Bool;
  private let m_selected: Bool;

  protected cb func OnInitialize() {
    this.m_root = this.GetRootCompoundWidget();
    this.m_label = this.GetChildWidgetByPath(n"titleAndCheckbox/FilterName") as inkText;
    this.m_label.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    this.m_checkbox = this.GetChildWidgetByPath(n"titleAndCheckbox/checkbox");
    this.m_selection = this.GetChildWidgetByPath(n"titleAndCheckbox/checkbox/checkbox");
    this.RegisterToCallback(n"OnRelease", this, n"OnRelease");
    this.RegisterToCallback(n"OnEnter", this, n"OnHoverOver");
    this.RegisterToCallback(n"OnLeave", this, n"OnHoverOut");
  }

  protected cb func OnRelease(evt: ref<inkPointerEvent>) {
    if evt.IsAction(n"click") && !this.m_disabled && !this.m_selected {
      this.TriggerChangeEvent();
    }
  }

  protected cb func OnHoverOver(evt: ref<inkPointerEvent>) {
    if !this.m_disabled {
      this.m_hovered = true;
      this.UpdateState();
    }
  }

  protected cb func OnHoverOut(evt: ref<inkPointerEvent>) {
    if !this.m_disabled {
      this.m_hovered = false;
      this.UpdateState();
    }
  }

  protected cb func OnOptionChange(evt: ref<ItemSourceOptionChange>) {
    this.m_selected = Equals(this.m_value, evt.value);
    this.UpdateState();
  }

  protected func UpdateView() {
    this.m_root.SetSize(Vector2(this.m_label.GetDesiredWidth() + 170.0, 80.0));
    this
      .m_label
      .SetText(
        GetLocalizedText("UI-EquipmentEx-WardrobeItemSource-" + ToString(this.m_value))
      );
    this.m_label.BindProperty(n"fontStyle", n"MainColors.BodyFontWeight");
    this.m_label.BindProperty(n"fontSize", n"MainColors.ReadableSmall");
    this.m_checkbox.SetVisible(true);
    this.m_label.SetMargin(inkMargin(20, 0, 0, 0));
    this
      .GetChildWidgetByPath(n"titleAndCheckbox")
      .SetMargin(inkMargin(0, 0, 0, 0));
    this.GetChildWidgetByPath(n"background").SetVisible(false);
  }

  protected func UpdateState() {
    this.m_selection.SetVisible(this.m_selected);
    if this.m_disabled {
      this.m_root.SetState(n"Default");
      this.m_root.SetOpacity(0.3);
    } else {
      this.m_root.SetOpacity(1.0);
      if this.m_hovered {
        this.m_root.SetState(n"Hover");
      } else {
        if this.m_selected {
          this.m_root.SetState(n"Selected");
        } else {
          this.m_root.SetState(n"Default");
        }
      }
      this
        .m_label
        .BindProperty(n"tintColor", this.m_selected ? n"MainColors.Blue" : n"MainColors.Red");
    }
  }

  protected func TriggerChangeEvent() {
    let evt = new ItemSourceOptionChange();
    evt.value = this.m_value;
    this.QueueEvent(evt);
  }

  public func SetData(value: WardrobeItemSource, selected: Bool) {
    this.m_value = value;
    this.m_selected = selected;
    this.UpdateView();
    this.UpdateState();
  }

  public func GetValue() -> WardrobeItemSource {
    return this.m_value;
  }

  public func IsSelected() -> Bool {
    return this.m_selected;
  }
}

enum OutfitListAction {
  Equip = 0,
  Unequip = 1,
  Save = 2,
}

class OutfitListEntryData {
  public let Name: CName;
  public let Title: String;
  public let Color: CName;
  public let Action: OutfitListAction;
  public let Postition: Int32 = 2147483647;
  public let IsRemovable: Bool;
  public let IsSelectable: Bool;
  public let IsSelected: Bool;
  public let TXEX_Controls: wref<WardrobeEditControls>;
}

class OutfitListDataView extends ScriptableDataView {
  public func UpdateView() {
    this.EnableSorting();
    this.Sort();
    this.DisableSorting();
  }

  public func SortItem(left: ref<IScriptable>, right: ref<IScriptable>) -> Bool {
    let leftEntry = left as OutfitListEntryData;
    let rightEntry = right as OutfitListEntryData;
    if leftEntry.Postition != rightEntry.Postition {
      return leftEntry.Postition < rightEntry.Postition;
    }
    return StrCmp(leftEntry.Title, rightEntry.Title) < 0;
  }
}

class OutfitListTemplateClassifier extends inkVirtualItemTemplateClassifier {
}

class OutfitListRefresh extends Event {
}

class OutfitListEntryClick extends Event {
  public let entry: ref<OutfitListEntryData>;
  public let action: ref<inkActionName>;
}

class OutfitListEntryHoverOver extends Event {
  public let entry: ref<OutfitListEntryData>;
}

class OutfitListEntryHoverOut extends Event {
  public let entry: ref<OutfitListEntryData>;
}

class OutfitListEntryController extends inkVirtualCompoundItemController {
  private let m_data: ref<OutfitListEntryData>;
  private let m_root: wref<inkCompoundWidget>;
  private let m_label: wref<inkText>;
  private let m_checkbox: wref<inkWidget>;
  private let m_selection: wref<inkWidget>;
  private let m_isDisabled: Bool;
  private let m_isHovered: Bool;

  protected cb func OnInitialize() {
    this.m_root = this.GetRootCompoundWidget();
    this.m_label = this.GetChildWidgetByPath(n"titleAndCheckbox/FilterName") as inkText;
    this.m_label.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    this.m_checkbox = this.GetChildWidgetByPath(n"titleAndCheckbox/checkbox");
    this.m_selection = this.GetChildWidgetByPath(n"titleAndCheckbox/checkbox/checkbox");
    this.RegisterToCallback(n"OnRelease", this, n"OnRelease");
    this.RegisterToCallback(n"OnEnter", this, n"OnHoverOver");
    this.RegisterToCallback(n"OnLeave", this, n"OnHoverOut");
  }

  protected cb func OnDataChanged(value: Variant) {
    this.m_data = FromVariant<ref<IScriptable>>(value) as OutfitListEntryData;
    if IsDefined(this.m_data) {
      this.UpdateView();
      this.UpdateState();
      this.TXEX_DrawPresetControls();
    }
  }

  protected cb func OnRefresh(evt: ref<OutfitListRefresh>) {
    if IsDefined(this.m_data) {
      this.UpdateView();
      this.UpdateState();
      this.TXEX_DrawPresetControls();
    }
  }

  protected cb func OnRelease(evt: ref<inkPointerEvent>) {
    if !this.m_isDisabled && this.TXEX_RowAcceptsInput() {
      this.TriggerClickEvent(evt.GetActionName());
    }
  }

  protected cb func OnHoverOver(evt: ref<inkPointerEvent>) {
    if !this.m_isDisabled && this.TXEX_RowAcceptsInput() {
      this.m_isHovered = true;
      this.UpdateState();
      this.TriggerHoverOverEvent();
    }
  }

  protected cb func OnHoverOut(evt: ref<inkPointerEvent>) {
    if !this.m_isDisabled && this.TXEX_RowAcceptsInput() {
      this.m_isHovered = false;
      this.UpdateState();
      this.TriggerHoverOutEvent();
    }
  }

  protected func UpdateView() {
    this.m_label.SetText(this.m_data.Title);
    if NotEquals(this.m_data.Color, n"") {
      this.m_label.BindProperty(n"tintColor", this.m_data.Color);
    } else {
      this.m_label.BindProperty(n"tintColor", n"MainColors.Red");
    }
    if this.m_data.IsSelectable {
      this.m_checkbox.SetVisible(true);
      this.m_selection.SetVisible(this.m_data.IsSelected);
      this.m_label.SetMargin(inkMargin(30.0, 0.0, 0.0, 0.0));
    } else {
      this.m_checkbox.SetVisible(false);
      this.m_label.SetMargin(inkMargin(10.0, 0.0, 0.0, 0.0));
    }
    DrawEquipmentPresetRow(this.m_label, this.m_data.Name);
  }

  private func TXEX_DrawPresetControls() {
    let controls = this.m_data.TXEX_Controls;
    if !IsDefined(controls) {
      return;
    }
    let actionRow = Equals(this.m_data.Action, OutfitListAction.Save);
    if !actionRow && controls.IsEditing() {
      this.m_isHovered = false;
    }
    controls.DrawKnownRow(this, actionRow, this.m_data.Name);
    controls.ApplyKnownRowState(this, actionRow);
  }

  private func TXEX_RowAcceptsInput() -> Bool {
    if !IsDefined(this.m_data) {
      return false;
    }
    let controls = this.m_data.TXEX_Controls;
    return !IsDefined(controls)
      || !controls.IsEditing()
      || Equals(this.m_data.Action, OutfitListAction.Save)
        && controls.UsesStockDraftRow();
  }

  protected func UpdateState() {
    if this.m_isDisabled {
      this.m_root.SetState(n"Default");
      this.m_root.SetOpacity(0.3);
    } else {
      this.m_root.SetOpacity(1.0);
      if this.m_isHovered {
        this.m_root.SetState(n"Hover");
      } else {
        if this.m_data.IsSelectable && this.m_data.IsSelected {
          this.m_root.SetState(n"Selected");
        } else {
          this.m_root.SetState(n"Default");
        }
      }
    }
  }

  protected func TriggerClickEvent(action: ref<inkActionName>) {
    let evt = new OutfitListEntryClick();
    evt.entry = this.m_data;
    evt.action = action;
    this.QueueEvent(evt);
  }

  protected func TriggerHoverOverEvent() {
    let evt = new OutfitListEntryHoverOver();
    evt.entry = this.m_data;
    this.QueueEvent(evt);
  }

  protected func TriggerHoverOutEvent() {
    let evt = new OutfitListEntryHoverOut();
    evt.entry = this.m_data;
    this.QueueEvent(evt);
  }
}

class OutfitManagerController extends inkLogicController {
  protected let m_player: wref<PlayerPuppet>;
  protected let m_outfitSystem: wref<OutfitSystem>;
  protected let m_wardrobeScreen: wref<WardrobeScreenController>;
  protected let m_buttonHints: wref<ButtonHints>;
  protected let m_outfitList: ref<inkVirtualListController>;
  protected let m_outfitListDataView: ref<OutfitListDataView>;
  protected let m_outfitListDataSource: ref<ScriptableDataSource>;
  protected let m_outfitListTemplateClassifier: ref<inkVirtualItemTemplateClassifier>;
  protected let m_outfitListScroll: wref<inkScrollController>;
  protected let m_popupToken: ref<inkGameNotificationToken>;
  protected let m_popupOutfit: CName;
  protected let m_enabled: Bool;
  private let m_txexPanel: ref<WardrobePresetPanel>;

  public func TXEX_IsEditing() -> Bool = IsDefined(this.m_txexPanel) && this.m_txexPanel.IsEditing();

  public func TXEX_ClosePresetPanel() {
    if IsDefined(this.m_txexPanel) {
      this.m_txexPanel.Close();
      this.m_txexPanel = null;
    }
  }

  protected cb func OnWardrobePanelUpdate(event: ref<WardrobePanelUpdate>) {
    if IsDefined(this.m_txexPanel) {
      let source: wref<WardrobeEditControls> = this.m_txexPanel.GetControls();
      if Equals(event.source, source) {
        let callback = new TransmogPresetPanelCallback();
        callback.manager = this;
        callback.source = source;
        GameInstance
          .GetDelaySystem(GetGameInstance())
          .DelayCallbackNextFrame(callback);
      }
    }
  }

  public func TXEX_UpdatePresetPanel(source: wref<WardrobeEditControls>) {
    if IsDefined(this.m_txexPanel) {
      let current: wref<WardrobeEditControls> = this.m_txexPanel.GetControls();
      if Equals(source, current) && this.m_txexPanel.Update() {
        this.RefreshList(true);
        if !this.m_txexPanel.IsEditing() {
          this.m_outfitSystem.TXEX_RememberEquippedOutfit(this.m_txexPanel.GetSelectedPreset());
        }
      }
    }
  }

  protected cb func OnInitialize() -> Bool {
    this.InitializeLayout();
    this.InitializeList();
  }

  public func Setup(
    outfitSystem: wref<OutfitSystem>,
    wardrobeScreen: wref<WardrobeScreenController>,
    buttonHints: wref<ButtonHints>
  ) {
    this.m_outfitSystem = outfitSystem;
    this.m_wardrobeScreen = wardrobeScreen;
    this.m_buttonHints = buttonHints;
    this.m_outfitSystem.UpdateLastUsedOutfit();
    this.TXEX_ClosePresetPanel();
    this.m_txexPanel = WardrobePresetPanel.Create(this, wardrobeScreen, outfitSystem, buttonHints);
    this.PopulateList();
    this.SetEnabled(true);
  }

  public func SetEnabled(enabled: Bool) {
    this.m_enabled = enabled;
    let widget = this.GetRootWidget();
    widget.SetInteractive(this.m_enabled);
    widget.SetOpacity(this.m_enabled ? 1.0 : 0.6);
  }

  protected func InitializeLayout() {
    this.m_outfitListScroll = this
      .GetChildWidgetByPath(n"scroll_wrapper")
      .GetControllerByType(n"inkScrollController") as inkScrollController;
    let scrollArea = this.GetChildWidgetByPath(n"scroll_wrapper/scroll_area");
    scrollArea.RegisterToCallback(n"OnScrollChanged", this, n"OnScrollChanged");
    let header = new inkVerticalPanel();
    header.SetName(n"header");
    header.SetChildMargin(inkMargin(130.0, 0.0, 20.0, 0.0));
    header.Reparent(this.GetRootCompoundWidget());
    let title = new inkText();
    title.SetName(n"title");
    title.SetText("LocKey#82878");
    title.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    title.SetLetterCase(textLetterCase.UpperCase);
    title.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    title.BindProperty(n"tintColor", n"MainColors.Red");
    title.BindProperty(n"fontStyle", n"MainColors.BodyFontWeight");
    title.BindProperty(n"fontSize", n"MainColors.ReadableFontSize");
    title.SetAnchor(inkEAnchor.TopLeft);
    title.SetMargin(inkMargin(0.0, 0.0, 0.0, 4.0));
    title.Reparent(header);
    let divider = new inkRectangle();
    divider.SetName(n"divider");
    divider.SetMargin(inkMargin(0.0, 0.0, 0.0, 15.0));
    divider.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    divider.BindProperty(n"tintColor", n"MainColors.Red");
    divider.SetOpacity(0.3);
    divider.SetSize(800.0, 3.0);
    divider.Reparent(header);
  }

  protected func InitializeList() {
    this.m_outfitListDataSource = new ScriptableDataSource();
    this.m_outfitListDataView = new OutfitListDataView();
    this.m_outfitListDataView.SetSource(this.m_outfitListDataSource);
    this.m_outfitListTemplateClassifier = new OutfitListTemplateClassifier();
    this.m_outfitList = this
      .GetChildWidgetByPath(n"scroll_wrapper/scroll_area/outfit_list")
      .GetController() as inkVirtualListController;
    this.m_outfitList.SetClassifier(this.m_outfitListTemplateClassifier);
    this.m_outfitList.SetSource(this.m_outfitListDataView);
  }

  protected func PopulateList() {
    if IsDefined(this.m_txexPanel) {
      this.m_txexPanel.CheckSelection();
    }
    let saveAction = new OutfitListEntryData();
    saveAction.Title = GetLocalizedTextByKey(n"UI-Wardrobe-SaveSet");
    saveAction.Color = n"MainColors.ActiveBlue";
    saveAction.Action = OutfitListAction.Save;
    saveAction.Postition = 1;
    let unequipAction = new OutfitListEntryData();
    unequipAction.Title = GetLocalizedTextByKey(n"UI-Wardrobe-NoOutfit");
    unequipAction.Action = OutfitListAction.Unequip;
    unequipAction.IsSelectable = true;
    unequipAction.IsSelected = !this.m_outfitSystem.IsActive() && !this.TXEX_IsEditing();
    unequipAction.Postition = 2;
    if IsDefined(this.m_txexPanel) {
      saveAction.TXEX_Controls = this.m_txexPanel.GetControls();
      unequipAction.TXEX_Controls = this.m_txexPanel.GetControls();
    }
    this.m_outfitListDataSource.Clear();
    this.m_outfitListDataSource.AppendItem(saveAction);
    this.m_outfitListDataSource.AppendItem(unequipAction);
    for outfitName in this.m_outfitSystem.GetOutfits() {
      this.AppendToList(outfitName, false);
    }
    this.m_outfitListDataView.UpdateView();
  }

  public func TXEX_BeginPresetEdit(id: CName) -> Bool =
    IsDefined(this.m_txexPanel) && this.m_txexPanel.BeginManagedEdit(id);

  protected func AppendToList(outfitName: CName, opt updateView: Bool) {
    let outfitEntry = new OutfitListEntryData();
    outfitEntry.Name = outfitName;
    outfitEntry.Title = NameToString(outfitName);
    outfitEntry.IsRemovable = true;
    outfitEntry.IsSelectable = true;
    outfitEntry.IsSelected = this.IsPresetRowSelected(outfitName);
    if IsDefined(this.m_txexPanel) {
      outfitEntry.TXEX_Controls = this.m_txexPanel.GetControls();
      outfitEntry.IsRemovable = this.m_txexPanel.CanDelete(outfitName);
    }
    this.m_outfitListDataSource.AppendItem(outfitEntry);
    if updateView {
      this.m_outfitListDataView.UpdateView();
    }
  }

  protected func RemoveFromList(outfitName: CName, opt updateView: Bool) {
    for data in this.m_outfitListDataSource.GetArray() {
      let outfitEntry = data as OutfitListEntryData;
      if Equals(outfitEntry.Name, outfitName) {
        this.m_outfitListDataSource.RemoveItem(outfitEntry);
        if updateView {
          this.m_outfitListDataView.UpdateView();
        }
        break;
      }
    }
  }

  protected func RefreshList(opt updateState: Bool) {
    if IsDefined(this.m_txexPanel) {
      this.m_txexPanel.CheckSelection();
    }
    if updateState {
      for data in this.m_outfitListDataSource.GetArray() {
        let outfitEntry = data as OutfitListEntryData;
        if outfitEntry.IsSelectable {
          outfitEntry.IsSelected = Equals(outfitEntry.Action, OutfitListAction.Unequip)
            ? !this.m_outfitSystem.IsActive() && !this.TXEX_IsEditing()
            : this.IsPresetRowSelected(outfitEntry.Name);
        }
      }
    }
    this.QueueEvent(new OutfitListRefresh());
  }

  private func IsPresetRowSelected(id: CName) -> Bool {
    if IsDefined(this.m_txexPanel) {
      return Equals(id, this.m_txexPanel.GetSelectedPreset());
    }
    return this.m_outfitSystem.IsEquipped(id);
  }

  protected cb func OnOutfitListEntryClick(evt: ref<OutfitListEntryClick>) {
    if !this.m_enabled {
      return;
    }
    if IsDefined(this.m_txexPanel)
      && this
        .m_txexPanel
        .GetControls()
        .RoutePresetClick(
          Equals(evt.entry.Action, OutfitListAction.Save),
          evt.action.IsAction(n"click")
        ) {
      return;
    }
    if evt.action.IsAction(n"click") && this.AccessOutfitSystem() {
      this.PlaySound(n"Button", n"OnPress");
      switch evt.entry.Action {
        case OutfitListAction.Equip:
          if this.m_outfitSystem.LoadOutfit(evt.entry.Name) && IsDefined(this.m_txexPanel) {
            this.m_txexPanel.Select(evt.entry.Name);
            this.RefreshList(true);
          }
          break;
        case OutfitListAction.Unequip:
          this.m_outfitSystem.Deactivate();
          if IsDefined(this.m_txexPanel) {
            this.m_txexPanel.Select(n"");
            this.RefreshList(true);
          }
          break;
        case OutfitListAction.Save:
          this.ShowSaveOutfitPopup();
          break;
      }
      this.ShowButtonHints(evt.entry);
      return;
    }
    if evt.action.IsAction(n"drop_item")
      && Equals(evt.entry.Action, OutfitListAction.Equip)
      && evt.entry.IsRemovable
      && this.AccessOutfitSystem() {
      this.ShowDeleteOutfitPopup(evt.entry.Name);
    }
  }

  protected cb func OnOutfitListEntryItemHoverOver(evt: ref<OutfitListEntryHoverOver>) {
    this.ShowButtonHints(evt.entry);
  }

  protected cb func OnOutfitListEntryItemHoverOut(evt: ref<OutfitListEntryHoverOut>) {
    this.ShowButtonHints(null);
  }

  protected cb func ShowSaveOutfitPopup() {
    OutfitSavePopup
      .Show(
        this.m_wardrobeScreen,
        this.m_outfitSystem,
        this.m_outfitSystem.GetLastUsedOutfit(),
        this
      );
  }

  public func OnOutfitSaved(outfitName: CName) {
    if Equals(outfitName, n"") {
      return;
    }
    if IsDefined(this.m_txexPanel) {
      this.m_outfitSystem.TXEX_RememberEquippedOutfit(outfitName);
      this.m_txexPanel.Select(outfitName);
    }
    this.PopulateList();
    if IsDefined(this.m_txexPanel) {
      this.RefreshList(true);
    }
  }

  protected cb func ShowDeleteOutfitPopup(outfitName: CName) {
    this.m_popupOutfit = outfitName;
    this.m_popupToken = GenericMessageNotification
      .Show(
        this.m_wardrobeScreen,
        GetLocalizedTextByKey(n"UI-Wardrobe-Deleteset"),
        GetLocalizedTextByKey(n"UI-Wardrobe-NotificationDeleteSet"),
        GenericMessageNotificationType.ConfirmCancel
      );
    this.m_popupToken.RegisterListener(this, n"OnDeleteOutfitPopupClosed");
  }

  protected cb func OnDeleteOutfitPopupClosed(data: ref<inkGameNotificationData>) {
    let resultData = data as GenericMessageNotificationCloseData;
    if Equals(resultData.result, GenericMessageNotificationResult.Confirm) {
      this.PlaySound(n"Item", n"OnDisassemble");
      if this.m_outfitSystem.DeleteOutfit(this.m_popupOutfit) {
        this.RemoveFromList(this.m_popupOutfit, true);
        if IsDefined(this.m_txexPanel) {
          this.RefreshList(true);
        }
      }
    }
    this.ResetPopupState();
  }

  protected func ResetPopupState() {
    this.m_popupOutfit = n"";
    this.m_popupToken = null;
  }

  protected func ShowButtonHints(entry: wref<OutfitListEntryData>) {
    this.m_buttonHints.RemoveButtonHint(n"click");
    this.m_buttonHints.RemoveButtonHint(n"drop_item");
    if IsDefined(this.m_txexPanel) {
      if IsDefined(entry) && Equals(entry.Action, OutfitListAction.Save) {
        let hint = this.m_txexPanel.ActionHint();
        if NotEquals(hint, "") {
          this.m_buttonHints.AddButtonHint(n"click", hint);
        }
      }
      if this.m_txexPanel.IsEditing() {
        return;
      }
    }
    if IsDefined(entry) {
      if entry.IsRemovable {
        this
          .m_buttonHints
          .AddButtonHint(n"drop_item", GetLocalizedTextByKey(n"UI-Wardrobe-Deleteset"));
      }
      if entry.IsSelectable && !entry.IsSelected {
        this
          .m_buttonHints
          .AddButtonHint(
            n"click",
            GetLocalizedTextByKey(n"Gameplay-Devices-Interactions-Equip")
          );
      }
    }
  }

  protected cb func OnOutfitUpdated(evt: ref<OutfitUpdated>) {
    if IsDefined(this.m_txexPanel) && evt.isActive && NotEquals(evt.outfitName, n"")
      && Equals(evt.outfitName, this.m_outfitSystem.GetLastUsedOutfit())
      && NotEquals(evt.outfitName, this.m_txexPanel.GetSelectedPreset()) {
      this.m_txexPanel.Select(evt.outfitName);
    }
    this.RefreshList(true);
  }

  protected cb func OnOutfitPartUpdated(evt: ref<OutfitPartUpdated>) {
    this.RefreshList(true);
  }

  protected cb func OnOutfitListUpdated(evt: ref<OutfitListUpdated>) {
    this.PopulateList();
  }

  protected cb func OnScrollChanged(value: Vector2) {
    this.RefreshList();
  }

  protected func AccessOutfitSystem() -> Bool {
    if this.m_outfitSystem.IsBlocked() {
      let notification = new UIMenuNotificationEvent();
      notification.m_notificationType = UIMenuNotificationType.InventoryActionBlocked;
      this.QueueEvent(notification);
      return false;
    }
    return true;
  }
}

class TransmogPresetPanelCallback extends DelayCallback {
  public let manager: wref<OutfitManagerController>;
  public let source: wref<WardrobeEditControls>;

  public func Call() {
    if IsDefined(this.manager) && IsDefined(this.source) {
      this.manager.TXEX_UpdatePresetPanel(this.source);
    }
  }
}

public class OutfitMappingPopup extends InMenuPopup {
  private let m_itemID: ItemID;
  private let m_slotID: TweakDBID;
  private let m_system: ref<OutfitSystem>;
  private let m_options: array<wref<OutfitSlotOptionController>>;
  private let m_arranged: Bool;

  protected cb func OnCreate() {
    super.OnCreate();
    let content = InMenuPopupContent.Create();
    content.SetTitle(this.m_system.GetItemName(this.m_itemID));
    content.Reparent(this);
    let panel = new inkHorizontalPanel();
    panel.SetMargin(inkMargin(0, 24, 0, 0));
    panel.Reparent(content.GetContainerWidget());
    let outfitSlots = OutfitConfig.OutfitSlots();
    let schema = [
      [n"Head", n"Face", n"Ears", n"Neck"],
      [n"Torso", n"Back", n"Waist", n"Body"],
      [n"Arms", n"Hands", n"Fingers"],
      [n"Legs", n"Feet", n"Toes"]
    ];
    for areas in schema {
      let column = new inkVerticalPanel();
      column.Reparent(panel);
      for area in areas {
        for outfitSlot in outfitSlots {
          if Equals(outfitSlot.slotArea, area) {
            let option = this.SpawnOption(column);
            option
              .SetData(outfitSlot, Equals(this.m_slotID, outfitSlot.slotID));
            ArrayPush(this.m_options, option);
          }
        }
        if NotEquals(area, ArrayLast(areas)) {
          let divider = new inkCanvas();
          divider.SetMargin(0, 0, 0, 40);
          divider.Reparent(column);
        }
      }
    }
    let footer = InMenuPopupFooter.Create();
    footer.Reparent(this);
    let confirmBtn = PopupButton.Create();
    confirmBtn.SetText(GetLocalizedTextByKey(n"UI-UserActions-Equip"));
    // GetLocalizedText("LocKey#23123")
    confirmBtn.SetInputAction(n"one_click_confirm");
    confirmBtn.Reparent(footer);
    let cancelBtn = PopupButton.Create();
    cancelBtn.SetText(GetLocalizedText("LocKey#22175"));
    cancelBtn.SetInputAction(n"cancel");
    cancelBtn.Reparent(footer);
  }

  protected func SpawnOption(parent: ref<inkCompoundWidget>) -> ref<OutfitSlotOptionController> {
    let widget = this
      .SpawnFromExternal(
        parent,
        r"equipment_ex\\gui\\wardrobe.inkwidget",
        n"OutfitListEntry:EquipmentEx.OutfitSlotOptionController"
      );
    return widget.GetController() as OutfitSlotOptionController;
  }

  protected cb func OnArrangeChildrenComplete() {
    if !this.m_arranged {
      for option in this.m_options {
        option.UpdateView();
      }
      this.m_arranged = true;
    }
  }

  protected cb func OnChange(evt: ref<OutfitSlotOptionChange>) {
    this.m_slotID = evt.slotID;
  }

  protected cb func OnConfirm() {
    this.m_system.AssignItem(this.m_itemID, this.m_slotID);
    if !this.m_system.IsEquipped(this.m_itemID) {
      this.m_system.EquipItem(this.m_itemID);
    }
  }

  public static func Show(requester: ref<inkGameController>, itemID: ItemID, system: ref<OutfitSystem>) {
    let popup = new OutfitMappingPopup();
    popup.m_itemID = itemID;
    popup.m_slotID = system.GetItemSlot(itemID);
    popup.m_system = system;
    popup.Open(requester);
  }

  func OnCancel() {
  }

  func OnShown() {
  }

  func OnReparent(parent: ref<inkCompoundWidget>) {
  }
}

public class OutfitSavePopup extends InMenuPopup {
  private let m_outfitSystem: wref<OutfitSystem>;
  private let m_requester: wref<inkGameController>;
  private let m_manager: wref<OutfitManagerController>;
  private let m_input: ref<HubTextInput>;
  private let m_warning: wref<inkText>;
  private let m_suggestedName: String;
  private let m_outfitName: CName;

  protected cb func OnCreate() {
    super.OnCreate();
    let content = InMenuPopupContent.Create();
    content.SetTitle(GetLocalizedTextByKey(n"UI-Wardrobe-SaveSet"));
    content.Reparent(this);
    let panel = new inkVerticalPanel();
    panel.SetMargin(inkMargin(0, 24, 0, 0));
    panel.Reparent(content.GetContainerWidget());
    let input = HubTextInput.Create();
    input.SetName(n"OutfitNameInput");
    input
      .SetDefaultText(GetLocalizedTextByKey(n"UI-Wardrobe-NotificationSaveSet"));
    input.SetLetterCase(textLetterCase.UpperCase);
    input.SetMaxLength(32);
    input.SetWidth(600.0);
    input.RegisterToCallback(n"OnInput", this, n"OnNameInput");
    input.Reparent(panel);
    let warning = new inkText();
    warning.SetName(n"overwrite_warning");
    warning.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    warning.SetLetterCase(textLetterCase.UpperCase);
    warning.SetFitToContent(true);
    warning.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    warning.BindProperty(n"fontSize", n"MainColors.ReadableXSmall");
    warning.BindProperty(n"tintColor", n"MainColors.Yellow");
    warning.SetMargin(inkMargin(0, 8, 0, 0));
    warning.SetHAlign(inkEHorizontalAlign.Left);
    warning.SetVAlign(inkEVerticalAlign.Top);
    warning.SetText(GetLocalizedTextByKey(n"UI-Wardrobe-OverwriteWarning"));
    warning.SetOpacity(0.0);
    warning.SetAffectsLayoutWhenHidden(true);
    warning.Reparent(panel);
    this.m_input = input;
    this.m_warning = warning;
    let footer = InMenuPopupFooter.Create();
    footer.Reparent(this);
    let confirmBtn = PopupButton.Create();
    confirmBtn.SetText(GetLocalizedTextByKey(n"UI-ResourceExports-Confirm"));
    confirmBtn.SetInputAction(n"one_click_confirm");
    confirmBtn.Reparent(footer);
    let cancelBtn = PopupButton.Create();
    cancelBtn.SetText(GetLocalizedText("LocKey#22175"));
    cancelBtn.SetInputAction(n"cancel");
    cancelBtn.Reparent(footer);
  }

  protected cb func OnInitialize() {
    super.OnInitialize();
    if NotEquals(this.m_suggestedName, "") {
      this.m_input.SetText(this.m_suggestedName);
    }
    this.m_input.SelectAll();
    this.m_input.RequestSetFocus();
    this.UpdateOverwriteWarning();
  }

  protected cb func OnNameInput(widget: wref<inkWidget>) {
    this.UpdateOverwriteWarning();
  }

  protected cb func OnConfirm() {
    let inputName = this.m_input.GetText();
    if Equals(inputName, "")
      || WardrobePresetPanel.RejectNewPresetName(inputName)
      || this.m_outfitSystem.HasOutfit(StringToName(inputName)) {
      this.UpdateOverwriteWarning();
      return;
    }
    this.m_outfitName = StringToName(inputName);
    if !this.m_outfitSystem.SaveOutfit(this.m_outfitName, false) {
      return;
    }
    if IsDefined(this.m_manager) {
      this.m_manager.OnOutfitSaved(this.m_outfitName);
    }
  }

  protected func UpdateOverwriteWarning() {
    let inputName = this.m_input.GetText();
    if WardrobePresetPanel.RejectNewPresetName(inputName) {
      this.m_warning.SetText("Outfit names cannot contain a period.");
      this.m_warning.SetOpacity(1.0);
      return;
    }
    let isOverwrite = NotEquals(inputName, "")
      && this.m_outfitSystem.HasOutfit(StringToName(inputName));
    this
      .m_warning
      .SetText("This outfit already exists. Select it and use Edit.");
    this.m_warning.SetOpacity(isOverwrite ? 1.0 : 0.0);
  }

  public func GetOutfitName() -> CName {
    return this.m_outfitName;
  }

  public static func Show(
    requester: ref<inkGameController>,
    outfitSystem: ref<OutfitSystem>,
    suggestedName: CName,
    list: ref<OutfitManagerController>
  ) -> ref<OutfitSavePopup> {
    let popup = new OutfitSavePopup();
    popup.m_outfitSystem = outfitSystem;
    popup.m_requester = requester;
    popup.m_manager = list;
    if NotEquals(suggestedName, n"") {
      popup.m_suggestedName = NameToString(suggestedName);
    }
    popup.Open(requester);
    return popup;
  }
}

class OutfitSlotOptionChange extends Event {
  public let slotID: TweakDBID;
}

class OutfitSlotOptionController extends inkButtonController {
  private let m_data: ExtraSlotConfig;
  private let m_root: wref<inkCompoundWidget>;
  private let m_label: wref<inkText>;
  private let m_checkbox: wref<inkWidget>;
  private let m_selection: wref<inkWidget>;
  private let m_disabled: Bool;
  private let m_hovered: Bool;
  private let m_selected: Bool;

  protected cb func OnInitialize() {
    this.m_root = this.GetRootCompoundWidget();
    this.m_label = this.GetChildWidgetByPath(n"titleAndCheckbox/FilterName") as inkText;
    this.m_label.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    this.m_checkbox = this.GetChildWidgetByPath(n"titleAndCheckbox/checkbox");
    this.m_selection = this.GetChildWidgetByPath(n"titleAndCheckbox/checkbox/checkbox");
    this.RegisterToCallback(n"OnRelease", this, n"OnRelease");
    this.RegisterToCallback(n"OnEnter", this, n"OnHoverOver");
    this.RegisterToCallback(n"OnLeave", this, n"OnHoverOut");
  }

  protected cb func OnRelease(evt: ref<inkPointerEvent>) {
    if evt.IsAction(n"click") && !this.m_disabled && !this.m_selected {
      this.TriggerChangeEvent();
    }
  }

  protected cb func OnHoverOver(evt: ref<inkPointerEvent>) {
    if !this.m_disabled {
      this.m_hovered = true;
      this.UpdateState();
    }
  }

  protected cb func OnHoverOut(evt: ref<inkPointerEvent>) {
    if !this.m_disabled {
      this.m_hovered = false;
      this.UpdateState();
    }
  }

  protected cb func OnOptionChange(evt: ref<OutfitSlotOptionChange>) {
    this.m_selected = Equals(this.m_data.slotID, evt.slotID);
    this.UpdateState();
  }

  protected func UpdateView() {
    this.m_root.SetSize(Vector2(this.m_label.GetDesiredWidth() + 170.0, 80.0));
    this.m_label.SetText(GetLocalizedText(this.m_data.displayName));
    this.m_label.BindProperty(n"fontStyle", n"MainColors.BodyFontWeight");
    this.m_label.BindProperty(n"fontSize", n"MainColors.ReadableSmall");
    this.m_checkbox.SetVisible(true);
    this.m_label.SetMargin(inkMargin(20, 0, 0, 0));
    this
      .GetChildWidgetByPath(n"titleAndCheckbox")
      .SetMargin(inkMargin(0, 0, 0, 0));
    this.GetChildWidgetByPath(n"background").SetVisible(false);
  }

  protected func UpdateState() {
    this.m_selection.SetVisible(this.m_selected);
    if this.m_disabled {
      this.m_root.SetState(n"Default");
      this.m_root.SetOpacity(0.3);
    } else {
      this.m_root.SetOpacity(1.0);
      if this.m_hovered {
        this.m_root.SetState(n"Hover");
      } else {
        if this.m_selected {
          this.m_root.SetState(n"Selected");
        } else {
          this.m_root.SetState(n"Default");
        }
      }
      this
        .m_label
        .BindProperty(n"tintColor", this.m_selected ? n"MainColors.Blue" : n"MainColors.Red");
    }
  }

  protected func TriggerChangeEvent() {
    let evt = new OutfitSlotOptionChange();
    evt.slotID = this.m_data.slotID;
    this.QueueEvent(evt);
  }

  public func SetData(data: ExtraSlotConfig, selected: Bool) {
    this.m_data = data;
    this.m_selected = selected;
    this.UpdateView();
    this.UpdateState();
  }

  public func GetSlotID() -> TweakDBID {
    return this.m_data.slotID;
  }

  public func IsSelected() -> Bool {
    return this.m_selected;
  }
}

public class RequirementsPopup {
  public static func Show(controller: ref<worlduiIGameController>) -> ref<inkGameNotificationToken> {
    let params = new inkTextParams();
    params.AddString("archive_xl_req", CompatibilityManager.RequiredArchiveXL());
    params.AddString("tweak_xl_req", CompatibilityManager.RequiredTweakXL());
    params.AddString("codeware_req", CompatibilityManager.RequiredCodeware());
    params.AddString("archive_xl_ver", ArchiveXL.Version());
    params.AddString("tweak_xl_ver", TweakXL.Version());
    params.AddString("codeware_ver", Codeware.Version());
    return GenericMessageNotification
      .Show(
        controller,
        GetLocalizedText("LocKey#11447"),
        GetLocalizedTextByKey(n"UI-EquipmentEx-NotificationRequirements"),
        params,
        GenericMessageNotificationType.OK
      );
  }
}

class SettingsButtonClick extends Event {
  public let action: ref<inkActionName>;
}

class SettingsButton extends inkCustomController {
  protected let m_frame: wref<inkImage>;
  protected let m_icon: wref<inkCompoundWidget>;

  protected cb func OnCreate() {
    let root = new inkCanvas();
    root.SetSize(110.0, 80.0);
    root.SetAnchorPoint(Vector2(0.5, 0.5));
    root.SetInteractive(true);
    let frame = new inkImage();
    frame.SetName(n"frame");
    frame.SetAnchor(inkEAnchor.Fill);
    frame.SetNineSliceScale(true);
    frame
      .SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    frame.SetTexturePart(n"status_cell_fg");
    frame
      .SetStyle(r"base\\gameplay\\gui\\common\\components\\toggles_style.inkstyle");
    frame.BindProperty(n"tintColor", n"FilterButton.frameColor");
    frame.BindProperty(n"opacity", n"FilterButton.frameOpacity");
    frame.Reparent(root);
    let icon = new inkVerticalPanel();
    icon.SetAnchor(inkEAnchor.Centered);
    icon.SetAnchorPoint(Vector2(0.5, 0.5));
    icon.SetChildMargin(inkMargin(0.0, 4.0, 0.0, 4.0));
    icon.Reparent(root);
    let i = 0;
    while i < 3 {
      let line = new inkRectangle();
      line.SetHAlign(inkEHorizontalAlign.Center);
      line.SetSize(Vector2(33.0, 2.0));
      line
        .SetStyle(r"base\\gameplay\\gui\\common\\components\\toggles_style.inkstyle");
      line.BindProperty(n"tintColor", n"FilterButton.iconColor");
      line.Reparent(icon);
      i += 1;
    }
    this.m_frame = frame;
    this.m_icon = icon;
    this.SetRootWidget(root);
  }

  protected cb func OnInitialize() {
    this.RegisterToCallback(n"OnClick", this, n"OnClick");
    this.RegisterToCallback(n"OnHoverOver", this, n"OnHoverOver");
    this.RegisterToCallback(n"OnHoverOut", this, n"OnHoverOut");
  }

  protected cb func OnClick(evt: ref<inkPointerEvent>) {
    this.TriggerClickEvent(evt.GetActionName());
  }

  protected cb func OnHoverOver(evt: ref<inkPointerEvent>) {
    this.GetRootWidget().SetState(n"Hover");
  }

  protected cb func OnHoverOut(evt: ref<inkPointerEvent>) {
    this.GetRootWidget().SetState(n"Default");
  }

  protected func TriggerClickEvent(action: ref<inkActionName>) {
    let evt = new SettingsButtonClick();
    evt.action = action;
    let uiSystem = GameInstance.GetUISystem(this.GetGame());
    uiSystem.QueueEvent(evt);
  }

  public static func Create() -> ref<SettingsButton> {
    let self = new SettingsButton();
    self.CreateInstance();
    return self;
  }

  func OnReparent(parent: ref<inkCompoundWidget>) {
  }
}

public class ViewSettingsPopup extends InMenuPopup {
  private let m_itemSource: WardrobeItemSource;
  private let m_viewManager: ref<ViewManager>;
  private let m_options: array<wref<ItemSourceOptionController>>;
  private let m_arranged: Bool;

  protected cb func OnCreate() {
    super.OnCreate();
    this.m_viewManager = ViewManager.GetInstance(this.GetGame());
    this.m_itemSource = this.m_viewManager.GetItemSource();
    let content = InMenuPopupContent.Create();
    content
      .SetTitle(GetLocalizedTextByKey(n"UI-EquipmentEx-WardrobeItemSource"));
    content.Reparent(this);
    let panel = new inkVerticalPanel();
    panel.SetMargin(inkMargin(0, 24, 0, 0));
    panel.Reparent(content.GetContainerWidget());
    for itemSource in [
      WardrobeItemSource.WardrobeStore,
      WardrobeItemSource.InventoryAndStash,
      WardrobeItemSource.InventoryOnly
    ] {
      let option = this.SpawnOption(panel);
      option.SetData(itemSource, Equals(this.m_itemSource, itemSource));
      ArrayPush(this.m_options, option);
    }
    let footer = InMenuPopupFooter.Create();
    footer.Reparent(this);
    let confirmBtn = PopupButton.Create();
    confirmBtn.SetText(GetLocalizedTextByKey(n"UI-ResourceExports-Confirm"));
    confirmBtn.SetInputAction(n"one_click_confirm");
    confirmBtn.Reparent(footer);
    let cancelBtn = PopupButton.Create();
    cancelBtn.SetText(GetLocalizedText("LocKey#22175"));
    cancelBtn.SetInputAction(n"cancel");
    cancelBtn.Reparent(footer);
  }

  protected func SpawnOption(parent: ref<inkCompoundWidget>) -> ref<ItemSourceOptionController> {
    let widget = this
      .SpawnFromExternal(
        parent,
        r"equipment_ex\\gui\\wardrobe.inkwidget",
        n"OutfitListEntry:EquipmentEx.ItemSourceOptionController"
      );
    return widget.GetController() as ItemSourceOptionController;
  }

  protected cb func OnArrangeChildrenComplete() {
    if !this.m_arranged {
      for option in this.m_options {
        option.UpdateView();
      }
      this.m_arranged = true;
    }
  }

  protected cb func OnChange(evt: ref<ItemSourceOptionChange>) {
    this.m_itemSource = evt.value;
  }

  protected cb func OnConfirm() {
    this.m_viewManager.SetItemSource(this.m_itemSource);
  }

  public static func Show(requester: ref<inkGameController>) {
    let popup = new ViewSettingsPopup();
    popup.Open(requester);
  }

  func OnCancel() {
  }

  func OnShown() {
  }

  func OnReparent(parent: ref<inkCompoundWidget>) {
  }
}

public class WardrobeHubBtnController extends WardrobeOutfitSlotController {
  protected cb func OnInitialize() -> Bool {
    super.OnInitialize();
    this.Setup(0, true, false, false);
    this.GetRootWidget().SetWidth(600);
    inkTextRef
      .SetText(
        this.m_slotNumberText,
        GetLocalizedTextByKey(n"UI-Wardrobe-Tooltip-OutfitInfoTitle")
      );
  }
}

public class WardrobeHubLinkController extends MenuItemController {
  protected cb func OnInitialize() -> Bool {
    super.OnInitialize();
    let data: MenuData;
    data.label = GetLocalizedTextByKey(n"UI-Wardrobe-Tooltip-OutfitInfoTitle");
    data.icon = n"ico_wardrobe";
    data.fullscreenName = n"inventory_screen";
    data.identifier = EnumInt(HubMenuItems.Inventory);
    data.parentIdentifier = EnumInt(HubMenuItems.None);
    this.Init(data);
  }
}

public class WardrobeScreenController extends inkPuppetPreviewGameController {
  protected let m_player: wref<PlayerPuppet>;
  protected let m_outfitSystem: wref<OutfitSystem>;
  protected let m_viewManager: wref<ViewManager>;
  protected let m_inventoryHelper: wref<InventoryHelper>;
  protected let m_paperdollHelper: wref<PaperdollHelper>;
  protected let m_delaySystem: wref<DelaySystem>;
  protected let m_uiScriptableSystem: wref<UIScriptableSystem>;
  protected let m_uiInventorySystem: wref<UIInventoryScriptableSystem>;
  protected let m_outfitManager: wref<OutfitManagerController>;
  protected let m_buttonHints: wref<ButtonHints>;
  protected let m_tooltipManager: wref<gameuiTooltipsManager>;
  protected let m_filtersContainer: ref<inkUniformGrid>;
  protected let m_filtersRadioGroup: ref<FilterRadioGroup>;
  protected let m_filterManager: ref<ItemCategoryFliterManager>;
  protected let m_itemDropQueue: array<ItemModParams>;
  protected let m_inventoryScrollArea: wref<inkCompoundWidget>;
  protected let m_inventoryScrollController: wref<inkScrollController>;
  protected let m_scrollResetPending: Bool;
  protected let m_scrollLastPosition: Float;
  protected let m_scrollLastDelta: Float;
  protected let m_inventoryGridArea: wref<inkWidget>;
  protected let m_inventoryGridController: wref<inkVirtualGridController>;
  protected let m_inventoryGridDataView: ref<InventoryGridDataView>;
  protected let m_inventoryGridDataSource: ref<ScriptableDataSource>;
  protected let m_inventoryGridTemplateClassifier: ref<inkVirtualItemTemplateClassifier>;
  protected let m_inventoryGridUpdateDelay: Float = 0.5;
  protected let m_inventoryGridUpdateDelayID: DelayID;
  protected let m_inventoryGridUpdatePending: Bool;
  protected let m_inventoryGridInitialized: Bool;
  protected let m_inventoryGridDirty: Bool;
  protected let m_inventoryGridPopulated: Bool;
  protected let m_inventoryGridDeferredPopulate: Bool;
  protected let m_inventoryGridBuilt: Bool;
  protected let m_inventoryGridSlots: array<ref<InventoryGridSlotData>>;
  protected let m_inventoryGridSlotMap: ref<inkHashMap>;
  protected let m_inventoryGridItems: array<ref<InventoryGridItemData>>;
  protected let m_inventoryGridItemMap: ref<inkHashMap>;
  protected let m_inventoryGridItemsManager: wref<UIInventoryItemsManager>;
  protected let m_searchInput: ref<HubTextInput>;
  protected let m_searchQuery: String;
  protected let m_searchUpdateDelay: Float = 0.25;
  protected let m_searchUpdateDelayID: DelayID;
  protected let m_inventoryBlackboard: wref<IBlackboard>;
  protected let m_itemAddedCallback: ref<CallbackHandle>;
  protected let m_itemRemovedCallback: ref<CallbackHandle>;
  protected let m_equipmentBlackboard: wref<IBlackboard>;
  protected let m_equipProgressCallback: ref<CallbackHandle>;
  protected let m_previewWrapper: wref<inkWidget>;
  protected let m_isPreviewMouseHold: Bool;
  protected let m_isCursorOverManager: Bool;
  protected let m_isCursorOverPreview: Bool;
  protected let m_cursorScreenPosition: Vector2;
  protected let m_itemDisplayContext: ref<ItemDisplayContextData>;
  protected let m_isEquipInProgress: Bool;

  protected cb func OnInitialize() -> Bool {
    super.OnInitialize();
    this.m_player = this.GetPlayerControlledObject() as PlayerPuppet;
    this.m_outfitSystem = OutfitSystem.GetInstance(this.m_player.GetGame());
    this.m_viewManager = ViewManager.GetInstance(this.m_player.GetGame());
    this.m_inventoryHelper = InventoryHelper.GetInstance(this.m_player.GetGame());
    this.m_paperdollHelper = PaperdollHelper.GetInstance(this.m_player.GetGame());
    this.m_delaySystem = GameInstance.GetDelaySystem(this.m_player.GetGame());
    this.m_uiScriptableSystem = UIScriptableSystem.GetInstance(this.m_player.GetGame());
    this.m_uiInventorySystem = UIInventoryScriptableSystem.GetInstance(this.m_player.GetGame());
    this.m_buttonHints = this
      .SpawnFromExternal(
        this.GetChildWidgetByPath(n"button_hints"),
        r"base\\gameplay\\gui\\common\\buttonhints.inkwidget",
        n"Root"
      )
      .GetController() as ButtonHints;
    this
      .m_buttonHints
      .AddButtonHint(n"back", GetLocalizedTextByKey(n"Common-Access-Close"));
    this.m_outfitManager = this
      .SpawnFromLocal(
        this.GetChildWidgetByPath(n"wrapper/wrapper"),
        n"OutfitManager:EquipmentEx.OutfitManagerController"
      )
      .GetController() as OutfitManagerController;
    let physical = IsOpeningPhysicalWardrobe();
    this.m_outfitManager.Setup(this.m_outfitSystem, this, this.m_buttonHints);
    if physical {
      let preset = TakeManagedEditRequest();
      if NotEquals(preset, n"") {
        this.m_outfitManager.TXEX_BeginPresetEdit(preset);
      }
    }
    this.m_inventoryScrollArea = this
      .GetChildWidgetByPath(n"wrapper/wrapper/vendorPanel/inventoryContainer") as inkCompoundWidget;
    this.m_inventoryScrollController = this.m_inventoryScrollArea.GetController() as inkScrollController;
    this.m_inventoryGridArea = this
      .m_inventoryScrollArea
      .GetWidget(n"stash_scroll_area_cache/scrollArea/vendor_virtualgrid");
    this.m_inventoryGridController = this.m_inventoryGridArea.GetController() as inkVirtualGridController;
    this.m_isCursorOverManager = false;
    this.m_isCursorOverPreview = false;
    this.m_tooltipManager = this.GetRootWidget().GetControllerByType(n"gameuiTooltipsManager") as gameuiTooltipsManager;
    this.m_tooltipManager.Setup(ETooltipsStyle.Menus);
    this.m_inventoryBlackboard = GameInstance
      .GetBlackboardSystem(this.m_player.GetGame())
      .Get(GetAllBlackboardDefs().UI_Inventory);
    this.m_itemAddedCallback = this
      .m_inventoryBlackboard
      .RegisterListenerVariant(
        GetAllBlackboardDefs().UI_Inventory.itemAdded,
        this,
        n"OnInventoryItemsChanged"
      );
    this.m_itemRemovedCallback = this
      .m_inventoryBlackboard
      .RegisterListenerVariant(
        GetAllBlackboardDefs().UI_Inventory.itemRemoved,
        this,
        n"OnInventoryItemsChanged"
      );
    this.m_equipmentBlackboard = GameInstance
      .GetBlackboardSystem(this.m_player.GetGame())
      .Get(GetAllBlackboardDefs().UI_Equipment);
    this.m_equipProgressCallback = this
      .m_equipmentBlackboard
      .RegisterListenerBool(
        GetAllBlackboardDefs().UI_Equipment.EquipmentInProgress,
        this,
        n"OnEquipmentProgress"
      );
    this.m_filtersContainer = this
      .GetChildWidgetByPath(
        n"wrapper/wrapper/vendorPanel/vendorHeader/inkHorizontalPanelWidget2/filtersContainer"
      ) as inkUniformGrid;
    this.m_filtersContainer.SetWrappingWidgetCount(2u);
    this.m_filterManager = ItemCategoryFliterManager.Make();
    this.m_filterManager.Clear();
    this.m_filterManager.AddFilter(ItemFilterCategory.AllItems);
    this.m_filterManager.AddFilter(ItemFilterCategory.Clothes);
    // Equipped
    this.m_filtersRadioGroup = this.m_filtersContainer.GetController() as FilterRadioGroup;
    this.m_filtersRadioGroup.SetData(this.m_filterManager.GetIntFiltersList());
    this
      .m_filtersRadioGroup
      .RegisterToCallback(n"OnValueChanged", this, n"OnFilterChange");
    this.m_filtersRadioGroup.Toggle(EnumInt(ItemFilterCategory.AllItems));
    this.m_previewWrapper = this.GetChildWidgetByPath(n"wrapper/preview");
    this.m_itemDisplayContext = ItemDisplayContextData.Make(this.m_player, ItemDisplayContext.GearPanel);
    this
      .m_outfitManager
      .RegisterToCallback(n"OnEnter", this, n"OnManagerHoverOver");
    this
      .m_outfitManager
      .RegisterToCallback(n"OnLeave", this, n"OnManagerHoverOut");
    this
      .m_previewWrapper
      .RegisterToCallback(n"OnPress", this, n"OnPreviewPress");
    this.m_previewWrapper.RegisterToCallback(n"OnAxis", this, n"OnPreviewAxis");
    this
      .m_previewWrapper
      .RegisterToCallback(n"OnRelative", this, n"OnPreviewRelative");
    this
      .m_previewWrapper
      .RegisterToCallback(n"OnEnter", this, n"OnPreviewHoverOver");
    this
      .m_previewWrapper
      .RegisterToCallback(n"OnLeave", this, n"OnPreviewHoverOut");
    this
      .RegisterToGlobalInputCallback(n"OnPostOnPress", this, n"OnGlobalPress");
    this
      .RegisterToGlobalInputCallback(n"OnPostOnRelease", this, n"OnGlobalRelease");
    this.RegisterToGlobalInputCallback(n"OnPostOnHold", this, n"OnGlobalHold");
    this
      .RegisterToGlobalInputCallback(n"OnPreOnRelative", this, n"OnGlobalRelative");
    this.RegisterToGlobalInputCallback(n"OnPreOnAxis", this, n"OnGlobalAxis");
    this.InitializeInventoryGrid();
    this.InitializeSearchField();
    this.InitializeGridButtons();
    if this.m_inventoryGridDeferredPopulate {
      this.m_inventoryGridDeferredPopulate = false;
      this.PopulateInventoryGrid();
    }
  }

  protected cb func OnUninitialize() -> Bool {
    if IsDefined(this.m_outfitManager) {
      this.m_outfitManager.TXEX_ClosePresetPanel();
    }
    super.OnUninitialize();
    this.PlaySound(n"GameMenu", n"OnClose");
    this.m_delaySystem.CancelDelay(this.m_inventoryGridUpdateDelayID);
    this.m_delaySystem.CancelDelay(this.m_searchUpdateDelayID);
    this.m_inventoryGridUpdatePending = false;
    this.m_inventoryGridInitialized = false;
    this.m_uiInventorySystem.FlushFullscreenCache();
    this.m_inventoryGridDataView.SetSource(null);
    this.m_inventoryGridController.SetSource(null);
    this.m_inventoryGridController.SetClassifier(null);
    this.m_inventoryGridTemplateClassifier = null;
    this.m_inventoryGridDataView = null;
    this.m_inventoryGridDataSource = null;
    this.m_inventoryGridSlotMap = null;
    this.m_inventoryGridItemMap = null;
    ArrayClear(this.m_inventoryGridSlots);
    ArrayClear(this.m_inventoryGridItems);
    this
      .UnregisterFromGlobalInputCallback(n"OnPostOnPress", this, n"OnGlobalPress");
    this
      .UnregisterFromGlobalInputCallback(n"OnPostOnRelease", this, n"OnGlobalRelease");
    this
      .UnregisterFromGlobalInputCallback(n"OnPostOnHold", this, n"OnGlobalHold");
    this
      .UnregisterFromGlobalInputCallback(n"OnPostOnRelative", this, n"OnGlobalRelative");
    this
      .UnregisterFromGlobalInputCallback(n"OnPreOnAxis", this, n"OnGlobalAxis");
    this
      .m_inventoryBlackboard
      .UnregisterListenerVariant(GetAllBlackboardDefs().UI_Inventory.itemAdded, this.m_itemAddedCallback);
    this
      .m_inventoryBlackboard
      .UnregisterListenerVariant(GetAllBlackboardDefs().UI_Inventory.itemRemoved, this.m_itemRemovedCallback);
    this
      .m_equipmentBlackboard
      .UnregisterListenerBool(
        GetAllBlackboardDefs().UI_Equipment.EquipmentInProgress,
        this.m_equipProgressCallback
      );
  }

  protected func InitializeSearchField() {
    let filterWrapper = this
      .GetChildWidgetByPath(n"wrapper/wrapper/vendorPanel/vendorHeader/inkHorizontalPanelWidget2") as inkCompoundWidget;
    let filterSpacing = this.m_filtersContainer.GetChildMargin();
    let searchWrapper = new inkCanvas();
    searchWrapper
      .SetMargin(inkMargin(filterSpacing.right, 0, 0, filterSpacing.bottom));
    searchWrapper.Reparent(filterWrapper);
    this.m_searchInput = HubTextInput.Create();
    this.m_searchInput.SetName(n"SearchTextInput");
    this
      .m_searchInput
      .SetDefaultText(GetLocalizedTextByKey(n"UI-Wardrobe-SearchByName"));
    this.m_searchInput.SetLetterCase(textLetterCase.UpperCase);
    this.m_searchInput.SetMaxLength(24);
    this
      .m_searchInput
      .RegisterToCallback(n"OnInput", this, n"OnSearchFieldInput");
    this.m_searchInput.Reparent(searchWrapper);
  }

  protected func InitializeGridButtons() {
    let headerWrapper = this
      .GetChildWidgetByPath(n"wrapper/wrapper/vendorPanel/vendorHeader/vendoHeaderWrapper") as inkCompoundWidget;
    let buttonPanel = new inkHorizontalPanel();
    buttonPanel.SetAnchor(inkEAnchor.TopRight);
    buttonPanel.SetAnchorPoint(Vector2(1.0, 0.0));
    buttonPanel.SetMargin(inkMargin(0.0, 186.0, 0.0, 0.0));
    buttonPanel.SetChildMargin(inkMargin(8.0, 0.0, 0.0, 0.0));
    buttonPanel.Reparent(headerWrapper);
    let modeBtn = SettingsButton.Create();
    modeBtn.Reparent(buttonPanel, this);
    modeBtn.GetRootWidget().SetMargin(inkMargin(0, 0, 10, 0));
    let expandBtn = CollapseButton.Create();
    expandBtn.SetFlipped(true);
    expandBtn.Reparent(buttonPanel, this);
    let collapseBtn = CollapseButton.Create();
    collapseBtn.SetCollapse(true);
    collapseBtn.Reparent(buttonPanel, this);
  }

  protected func InitializeInventoryGrid() {
    this.m_inventoryGridDataSource = new ScriptableDataSource();
    this.m_inventoryGridDataView = new InventoryGridDataView();
    this.m_inventoryGridDataView.SetViewManager(this.m_viewManager);
    this
      .m_inventoryGridDataView
      .BindUIScriptableSystem(this.m_uiScriptableSystem);
    this.m_inventoryGridDataView.SetFilterType(ItemFilterCategory.AllItems);
    this.m_inventoryGridDataView.SetSortMode(ItemSortMode.Default);
    this.m_inventoryGridDataView.SetSource(this.m_inventoryGridDataSource);
    this.m_inventoryGridTemplateClassifier = new InventoryGridTemplateClassifier();
    this
      .m_inventoryGridController
      .SetClassifier(this.m_inventoryGridTemplateClassifier);
    this.m_inventoryGridController.SetSource(this.m_inventoryGridDataView);
    this.m_inventoryGridSlotMap = new inkHashMap();
    this.m_inventoryGridItemMap = new inkHashMap();
    this.m_inventoryGridItemsManager = this.m_uiInventorySystem.GetInventoryItemsManager();
    this.m_inventoryGridInitialized = true;
    this.m_inventoryGridDirty = true;
    this.m_inventoryGridDeferredPopulate = true;
  }

  protected func PopulateInventoryGrid() {
    if !this.m_inventoryGridInitialized {
      return;
    }
    this.m_inventoryGridDirty = false;
    this.m_inventoryGridPopulated = true;
    this.m_inventoryGridBuilt = false;
    this.m_inventoryGridSlotMap.Clear();
    this.m_inventoryGridItemMap.Clear();
    ArrayClear(this.m_inventoryGridSlots);
    ArrayClear(this.m_inventoryGridItems);
    let cache = WardrobeCache.GetInstance(this.m_player.GetGame());
    if !cache.IsReady() {
      cache.StartBuild(this.m_itemDropQueue);
      this.WaitForInventoryGrid();
      return;
    }
    this.FillInventoryGridFromCache(cache);
  }

  protected func FillInventoryGridFromCache(cache: ref<WardrobeCache>) {
    this.m_inventoryGridSlots = cache.GetSlots();
    for uiSlotData in this.m_inventoryGridSlots {
      this
        .m_inventoryGridSlotMap
        .Insert(TDBID.ToNumber(uiSlotData.ItemData.SlotID), uiSlotData);
      for uiItemData in uiSlotData.Children {
        ArrayPush(this.m_inventoryGridItems, uiItemData);
        this
          .m_inventoryGridItemMap
          .Insert(ItemID.GetCombinedHash(uiItemData.Item.GetID()), uiItemData);
      }
    }
    this.PublishInventoryGrid();
  }

  protected func WaitForInventoryGrid() {
    this
      .m_delaySystem
      .DelayCallback(PollInventoryGridCallback.Create(this), 0.1, false);
  }

  protected cb func PollInventoryGrid() {
    if !this.m_inventoryGridInitialized || this.m_inventoryGridBuilt {
      return;
    }
    let cache = WardrobeCache.GetInstance(this.m_player.GetGame());
    if !cache.IsReady() {
      this.WaitForInventoryGrid();
      return;
    }
    ArrayClear(this.m_inventoryGridSlots);
    ArrayClear(this.m_inventoryGridItems);
    this.m_inventoryGridSlotMap.Clear();
    this.m_inventoryGridItemMap.Clear();
    this.FillInventoryGridFromCache(cache);
    this.m_inventoryScrollController.UpdateScrollPositionFromScrollArea();
  }

  protected func PublishInventoryGrid() {
    let finalItems: array<ref<IScriptable>>;
    for uiSlotData in this.m_inventoryGridSlots {
      if ArraySize(uiSlotData.Children) > 0 {
        uiSlotData.UpdateActiveItem();
        ArrayPush(finalItems, uiSlotData);
        for uiItemData in uiSlotData.Children {
          ArrayPush(finalItems, uiItemData);
        }
      }
    }
    this.m_inventoryGridBuilt = true;
    this.m_inventoryGridDataView.SetSlots(this.m_inventoryGridSlots);
    this.m_inventoryGridDataSource.Reset(finalItems);
    this.m_inventoryGridDataView.UpdateView();
  }

  protected func RefreshInventoryGrid() {
    if !this.m_inventoryGridInitialized {
      return;
    }
    if this.m_inventoryGridDirty || !this.m_inventoryGridPopulated {
      this.PopulateInventoryGrid();
    } else if this.m_inventoryGridBuilt {
      this.m_inventoryGridDataView.RefreshVisibility();
      this.m_inventoryGridDataView.UpdateView();
    }
    this.m_inventoryScrollController.UpdateScrollPositionFromScrollArea();
  }

  protected func RefreshInventoryGridItem(itemID: ItemID) {
    if !this.m_inventoryGridInitialized {
      return;
    }
    if !this.m_inventoryGridPopulated || this.m_inventoryGridDirty {
      return;
    }
    if !this.m_inventoryGridBuilt {
      this.RefreshInventoryGrid();
      return;
    }
    let uiItem = this.m_inventoryGridItemMap.Get(ItemID.GetCombinedHash(itemID)) as InventoryGridItemData;
    if !IsDefined(uiItem) {
      return;
    }
    let slot = uiItem.Parent;
    if !IsDefined(slot) {
      return;
    }
    for child in slot.Children {
      child.IsEquipped = this.m_outfitSystem.IsEquipped(child.SourceItemID);
      this.m_inventoryGridDataView.RefreshItem(child);
    }
    slot.UpdateActiveItem();
  }

  protected func RestoreScrollPosition() {
    this
      .m_inventoryScrollController
      .SetScrollPosition(
        this.m_scrollLastPosition
          * this.m_scrollLastDelta
          / this.m_inventoryScrollController.scrollDelta
      );
  }

  protected cb func QueueScrollPositionRestore() {
    this.m_scrollLastPosition = this.m_inventoryScrollController.position;
    this.m_scrollLastDelta = this.m_inventoryScrollController.scrollDelta;
    this
      .m_delaySystem
      .DelayCallbackNextFrame(RestoreInventoryScrollCallback.Create(this));
  }

  protected func UpdateScrollPosition(opt forceReset: Bool) {
    if forceReset || this.m_scrollResetPending {
      this.m_inventoryScrollController.SetScrollPosition(0.0);
      this.m_scrollResetPending = false;
    }
  }

  protected cb func InvalidateInventoryGrid(opt resetScroll: Bool) {
    if resetScroll {
      this.m_scrollResetPending = true;
    }
    WardrobeCache.GetInstance(this.m_player.GetGame()).Invalidate();
    this.m_inventoryGridDirty = true;
    this.m_inventoryGridUpdatePending = true;
    this.m_delaySystem.CancelDelay(this.m_inventoryGridUpdateDelayID);
    this.m_inventoryGridUpdateDelayID = this
      .m_delaySystem
      .DelayCallback(
        UpdateInventoryGridCallback.Create(this),
        this.m_inventoryGridUpdateDelay,
        false
      );
  }

  protected cb func OnOutfitUpdated(evt: ref<OutfitUpdated>) {
    if !this.m_inventoryGridBuilt {
      return;
    }
    this.RefreshInventoryGrid();
  }

  protected cb func OnOutfitPartUpdated(evt: ref<OutfitPartUpdated>) {
    this.RefreshInventoryGridItem(evt.itemID);
  }

  protected cb func OnItemListUpdated(evt: ref<OutfitMappingUpdated>) {
    this.InvalidateInventoryGrid(true);
  }

  protected cb func OnItemSourceUpdated(evt: ref<ItemSourceUpdated>) {
    this.InvalidateInventoryGrid(true);
  }

  protected cb func OnDropQueueUpdated(evt: ref<DropQueueUpdatedEvent>) {
    this.m_itemDropQueue = evt.m_dropQueue;
    if this.m_inventoryGridInitialized {
      this.InvalidateInventoryGrid();
    }
  }

  protected cb func OnInventoryItemsChanged(value: Variant) {
    let data = FromVariant<ItemRemovedData>(value);
    if ItemID.IsValid(data.itemID) && this.m_outfitSystem.IsEquippable(data.itemID) {
      this.InvalidateInventoryGrid();
    }
  }

  protected cb func OnEquipmentProgress(inProgress: Bool) {
  }

  protected cb func OnFilterChange(controller: wref<inkRadioGroupController>, selectedIndex: Int32) {
    this.UpdateScrollPosition(true);
    this
      .m_inventoryGridDataView
      .SetFilterType(this.m_filterManager.GetAt(selectedIndex));
    this.m_inventoryGridDataView.RefreshVisibility();
    this.m_inventoryGridDataView.UpdateView();
  }

  protected cb func OnSearchFieldInput(widget: wref<inkWidget>) {
    this.m_delaySystem.CancelDelay(this.m_searchUpdateDelayID);
    this.m_searchUpdateDelayID = this
      .m_delaySystem
      .DelayCallback(UpdateSearchQueryCallback.Create(this), this.m_searchUpdateDelay, false);
  }

  protected cb func ApplySearchQuery() {
    let searchQuery = this.m_searchInput.GetText();
    if Equals(searchQuery, this.m_searchQuery) {
      return;
    }
    this.m_searchQuery = searchQuery;
    this.UpdateScrollPosition(true);
    this.m_inventoryGridDataView.SetSearchQuery(searchQuery);
    this.m_inventoryGridDataView.RefreshVisibility();
    this.m_inventoryGridDataView.UpdateView();
  }

  protected final func ShowItemTooltip(widget: wref<inkWidget>, item: wref<UIInventoryItem>) {
    this.m_tooltipManager.HideTooltips();
    if IsDefined(item) {
      let data = UIInventoryItemTooltipWrapper.Make(item, this.m_itemDisplayContext);
      this
        .m_tooltipManager
        .ShowTooltipAtWidget(n"itemTooltip", widget, data, gameuiETooltipPlacement.RightTop);
    }
  }

  protected final func ShowItemButtonHints(item: wref<UIInventoryItem>) {
    this.m_buttonHints.RemoveButtonHint(n"equip_item");
    this.m_buttonHints.RemoveButtonHint(n"unequip_item");
    this.m_buttonHints.RemoveButtonHint(n"upgrade_perk");
    this.m_buttonHints.RemoveButtonHint(n"drop_item");
    let cursorContext = n"Default";
    let cursorData: ref<MenuCursorUserData>;
    if IsDefined(item) && ItemID.IsValid(item.ID) {
      let canAdjust = !IsDefined(this.m_outfitManager) || !this.m_outfitManager.TXEX_IsEditing();
      if canAdjust {
        cursorData = new MenuCursorUserData();
        cursorData.SetAnimationOverride(n"hoverOnHoldToComplete");
        cursorData.AddAction(n"upgrade_perk");
        cursorContext = n"HoldToComplete";
        if !item.IsEquipped() {
          this
            .m_buttonHints
            .AddButtonHint(n"drop_item", GetLocalizedTextByKey(n"UI-UserActions-Drop"));
        }
        this
          .m_buttonHints
          .AddButtonHint(
            n"upgrade_perk",
            "["
              + GetLocalizedText("Gameplay-Devices-Interactions-Helpers-Hold")
              + "] "
              + GetLocalizedTextByKey(n"UI-UserActions-Equip")
              + "..."
          );
      }
      if item.IsEquipped() {
        this
          .m_buttonHints
          .AddButtonHint(n"unequip_item", GetLocalizedTextByKey(n"UI-UserActions-Unequip"));
      } else {
        this
          .m_buttonHints
          .AddButtonHint(n"equip_item", GetLocalizedTextByKey(n"UI-UserActions-Equip"));
      }
    }
    this.SetCursorContext(cursorContext, cursorData);
  }

  protected cb func OnInventoryItemClick(evt: ref<ItemDisplayClickEvent>) {
    if this.m_isEquipInProgress {
      return;
    }
    if evt.actionName.IsAction(n"equip_item") {
      if !evt.uiInventoryItem.IsEquipped() && this.AccessOutfitSystem() {
        if this.m_outfitSystem.EquipItem(evt.uiInventoryItem.ID) {
          this.ShowItemButtonHints(evt.uiInventoryItem);
        }
      }
      return;
    }
    if evt.actionName.IsAction(n"unequip_item") {
      if evt.uiInventoryItem.IsEquipped() && this.AccessOutfitSystem() {
        if this.m_outfitSystem.UnequipItem(evt.uiInventoryItem.ID) {
          this.ShowItemButtonHints(evt.uiInventoryItem);
        }
      }
      return;
    }
    if evt.actionName.IsAction(n"drop_item") {
      if IsDefined(this.m_outfitManager) && this.m_outfitManager.TXEX_IsEditing() {
        return;
      }
      if !evt.uiInventoryItem.IsEquipped() {
        this.m_inventoryHelper.DiscardItem(evt.uiInventoryItem.ID);
        this.m_inventoryGridDirty = true;
        this.PopulateInventoryGrid();
        this.QueueScrollPositionRestore();
      }
      return;
    }
  }

  protected cb func OnInventoryItemHold(evt: ref<ItemDisplayHoldEvent>) {
    if this.m_isEquipInProgress
      || IsDefined(this.m_outfitManager) && this.m_outfitManager.TXEX_IsEditing() {
      return;
    }
    if evt.actionName.IsAction(n"upgrade_perk") {
      OutfitMappingPopup
        .Show(this, evt.uiInventoryItem.ID, this.m_outfitSystem);
    }
  }

  protected cb func OnInventoryItemHoverOver(evt: ref<ItemDisplayHoverOverEvent>) {
    this.ShowItemButtonHints(evt.uiInventoryItem);
    this.ShowItemTooltip(evt.widget, evt.uiInventoryItem);
  }

  protected cb func OnInventoryItemHoverOut(evt: ref<ItemDisplayHoverOutEvent>) {
    this.ShowItemButtonHints(null);
    this.m_tooltipManager.HideTooltips();
  }

  protected final func ShowSlotButtonHints(slot: wref<InventoryGridSlotData>) {
    this.m_buttonHints.RemoveButtonHint(n"click");
    if IsDefined(slot) {
      this
        .m_buttonHints
        .AddButtonHint(
          n"click",
          slot.IsCollapsed ? GetLocalizedTextByKey(n"Common-Access-Open") : GetLocalizedTextByKey(n"Common-Access-Close")
        );
    }
  }

  protected final func ShowGridButtonHints() {
    if this.m_player.PlayerLastUsedPad()
      && !this.m_isCursorOverManager
      && !this.m_isCursorOverPreview {
      this
        .m_buttonHints
        .AddButtonHint(n"world_map_menu_zoom_to_mappin", GetLocalizedText("LocKey#17809"));
    } else {
      this.m_buttonHints.RemoveButtonHint(n"world_map_menu_zoom_to_mappin");
    }
  }

  protected cb func OnInventoryGridSlotClick(evt: ref<InventoryGridSlotClick>) {
    if evt.action.IsAction(n"click") {
      this.PlaySound(n"Button", n"OnPress");
      this.m_inventoryGridDataView.ToggleCollapsed(evt.slot.ItemData.SlotID);
      this.m_inventoryGridDataView.RefreshVisibility();
      this.m_inventoryGridDataView.UpdateView();
      this.QueueScrollPositionRestore();
      this.ShowSlotButtonHints(evt.slot);
    }
  }

  protected cb func OnInventoryGridSlotItemHoverOver(evt: ref<InventoryGridSlotHoverOver>) {
    this.ShowSlotButtonHints(evt.slot);
  }

  protected cb func OnInventoryGridSlotItemHoverOut(evt: ref<InventoryGridSlotHoverOut>) {
    this.ShowSlotButtonHints(null);
  }

  protected cb func OnInventoryGridCollapseClick(evt: ref<CollapseButtonClick>) {
    if evt.action.IsAction(n"click") {
      this.m_inventoryGridDataView.SetCollapsed(evt.collapse);
      this.m_inventoryGridDataView.RefreshVisibility();
      this.m_inventoryGridDataView.UpdateView();
      this.QueueScrollPositionRestore();
    }
  }

  protected cb func OnInventoryGridSettingsClick(evt: ref<SettingsButtonClick>) {
    if evt.action.IsAction(n"click") {
      ViewSettingsPopup.Show(this);
    }
  }

  protected cb func OnManagerHoverOver(evt: ref<inkPointerEvent>) -> Bool {
    this.m_isCursorOverManager = true;
  }

  protected cb func OnManagerHoverOut(evt: ref<inkPointerEvent>) -> Bool {
    this.m_isCursorOverManager = false;
  }

  protected cb func OnPreviewHoverOver(evt: ref<inkPointerEvent>) -> Bool {
    this
      .m_buttonHints
      .AddButtonHint(
        n"drop_item",
        GetLocalizedTextByKey(n"UI-UserActions-Unequip")
          + " "
          + GetLocalizedTextByKey(n"UI-Filters-AllItems")
      );
    if this.m_player.PlayerLastUsedKBM() {
      this
        .m_buttonHints
        .AddButtonHint(n"mouse_wheel", GetLocalizedTextByKey(n"UI-ScriptExports-Zoom0"));
      this
        .m_buttonHints
        .AddButtonHint(n"mouse_left", GetLocalizedTextByKey(n"UI-ResourceExports-Rotate"));
    } else {
      this
        .m_buttonHints
        .AddButtonHint(n"right_stick_y", GetLocalizedTextByKey(n"UI-ScriptExports-Zoom0"));
      this
        .m_buttonHints
        .AddButtonHint(n"right_stick_x", GetLocalizedTextByKey(n"UI-ResourceExports-Rotate"));
    }
    this.m_isCursorOverPreview = true;
  }

  protected cb func OnPreviewHoverOut(evt: ref<inkPointerEvent>) -> Bool {
    this.m_buttonHints.RemoveButtonHint(n"drop_item");
    this.m_buttonHints.RemoveButtonHint(n"mouse_wheel");
    this.m_buttonHints.RemoveButtonHint(n"mouse_left");
    this.m_buttonHints.RemoveButtonHint(n"right_stick_y");
    this.m_buttonHints.RemoveButtonHint(n"right_stick_x");
    this.m_isCursorOverPreview = false;
  }

  protected cb func OnPreviewPress(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"click") {
      let cursorPos = evt.GetScreenSpacePosition();
      let screenSize = ScreenHelper.GetScreenSize(this.m_player.GetGame());
      this.m_cursorScreenPosition = Vector2(cursorPos.X / screenSize.X, cursorPos.Y / screenSize.Y);
    }
    if evt.IsAction(n"mouse_left") {
      this.m_isPreviewMouseHold = true;
      let cursorEvent = new inkMenuLayer_SetCursorVisibility();
      cursorEvent.Init(false);
      this.QueueEvent(cursorEvent);
    }
  }

  protected cb func OnPreviewAxis(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"right_stick_x") {
      this.RotatePreview(evt.GetAxisData(), 0.5);
    }
    if evt.IsAction(n"right_stick_y") && AbsF(evt.GetAxisData()) >= 0.85 {
      this.SetPreviewCamera(evt.GetAxisData() > 0.0);
    }
  }

  protected cb func OnPreviewRelative(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"mouse_wheel") && evt.GetAxisData() != 0.0 {
      this.SetPreviewCamera(evt.GetAxisData() > 0.0);
    }
  }

  protected cb func OnGlobalPress(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"mouse_left") {
      if !IsDefined(evt.GetTarget()) || !evt.GetTarget().CanSupportFocus() {
        this.RequestSetFocus(null);
      }
    }
  }

  protected cb func OnGlobalRelease(evt: ref<inkPointerEvent>) -> Bool {
    if this.m_isPreviewMouseHold && evt.IsAction(n"mouse_left") {
      this.m_isPreviewMouseHold = false;
      let cursorEvent = new inkMenuLayer_SetCursorVisibility();
      cursorEvent.Init(true, this.m_cursorScreenPosition);
      this.QueueEvent(cursorEvent);
      evt.Consume();
    }
    if !this.m_isCursorOverManager
      && !this.m_isCursorOverPreview
      && this.m_player.PlayerLastUsedPad()
      && evt.IsAction(n"world_map_menu_zoom_to_mappin") {
      this.m_inventoryGridDataView.ToggleCollapsed();
      this.m_inventoryGridDataView.RefreshVisibility();
      this.m_inventoryGridDataView.UpdateView();
      this.QueueScrollPositionRestore();
    }
    if this.m_isCursorOverPreview
      && evt.IsAction(n"drop_item")
      && this.AccessOutfitSystem() {
      this.m_outfitSystem.UnequipAll();
    }
  }

  protected cb func OnGlobalHold(evt: ref<inkPointerEvent>) -> Bool {
  }

  protected cb func OnGlobalAxis(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"right_stick_x") || evt.IsAction(n"right_stick_y") {
      this
        .m_inventoryScrollController
        .SetScrollEnabled(!this.m_isCursorOverManager && !this.m_isCursorOverPreview);
    }
    this.ShowGridButtonHints();
  }

  protected cb func OnGlobalRelative(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"mouse_wheel") {
      this
        .m_inventoryScrollController
        .SetScrollEnabled(!this.m_isCursorOverManager && !this.m_isCursorOverPreview);
    }
    if this.m_isPreviewMouseHold && evt.IsAction(n"mouse_x") {
      this.RotatePreview(evt.GetAxisData(), 1.0, true);
    }
    if evt.IsAction(n"mouse_x") || evt.IsAction(n"mouse_y") {
      this.ShowGridButtonHints();
    }
  }

  protected func RotatePreview(offset: Float, speed: Float, opt clamp: Bool) {
    let puppet = this.m_paperdollHelper.GetPreview();
    if clamp {
      if offset > 0.0 {
        offset = ClampF(offset / puppet.m_maxMousePointerOffset, 0.5, 1.0);
      } else {
        offset = ClampF(offset / puppet.m_maxMousePointerOffset, -1.0, -0.5);
      }
    }
    puppet.Rotate(offset * speed * puppet.m_mouseRotationSpeed);
  }

  protected func SetPreviewCamera(zoomIn: Bool) {
    let puppet = this.m_paperdollHelper.GetPreview();
    let zoomArea = zoomIn ? InventoryPaperdollZoomArea.Head : InventoryPaperdollZoomArea.Default;
    let setCameraSetupEvent = new gameuiPuppetPreview_SetCameraSetupEvent();
    setCameraSetupEvent.setupIndex = Cast<Uint32>(EnumInt(zoomArea));
    puppet.QueueEvent(setCameraSetupEvent);
  }

  protected func AccessOutfitSystem() -> Bool {
    if this.m_outfitSystem.IsBlocked() {
      let notification = new UIMenuNotificationEvent();
      notification.m_notificationType = UIMenuNotificationType.InventoryActionBlocked;
      this.QueueEvent(notification);
      return false;
    }
    return true;
  }
}

class PollInventoryGridCallback extends DelayCallback {
  protected let m_controller: wref<WardrobeScreenController>;

  public func Call() {
    if IsDefined(this.m_controller) {
      this.m_controller.PollInventoryGrid();
    }
  }

  public static func Create(controller: ref<WardrobeScreenController>) -> ref<PollInventoryGridCallback> {
    let self = new PollInventoryGridCallback();
    self.m_controller = controller;
    return self;
  }
}

class UpdateInventoryGridCallback extends DelayCallback {
  protected let m_controller: wref<WardrobeScreenController>;

  public func Call() {
    if IsDefined(this.m_controller) {
      this.m_controller.m_inventoryGridUpdatePending = false;
      EquipmentSystem
        .GetData(this.m_controller.m_player)
        .GetInventoryManager()
        .MarkToRebuild();
      this.m_controller.UpdateScrollPosition();
      this.m_controller.RefreshInventoryGrid();
    }
  }

  public static func Create(controller: ref<WardrobeScreenController>) -> ref<UpdateInventoryGridCallback> {
    let self = new UpdateInventoryGridCallback();
    self.m_controller = controller;
    return self;
  }
}

class RestoreInventoryScrollCallback extends DelayCallback {
  protected let m_controller: wref<WardrobeScreenController>;

  public func Call() {
    if IsDefined(this.m_controller) {
      this.m_controller.RestoreScrollPosition();
    }
  }

  public static func Create(controller: ref<WardrobeScreenController>) -> ref<RestoreInventoryScrollCallback> {
    let self = new RestoreInventoryScrollCallback();
    self.m_controller = controller;
    return self;
  }
}

class UpdateSearchQueryCallback extends DelayCallback {
  protected let m_controller: wref<WardrobeScreenController>;

  public func Call() {
    if IsDefined(this.m_controller) {
      this.m_controller.ApplySearchQuery();
    }
  }

  public static func Create(controller: ref<WardrobeScreenController>) -> ref<UpdateSearchQueryCallback> {
    let self = new UpdateSearchQueryCallback();
    self.m_controller = controller;
    return self;
  }
}

