module TransmogEX.Locations

import TransmogEX.Diagnostics.Info

// The checked 2.51 free-roam scenes share entry 47 and the rearm hub 179.
// Keep the original caption, icon, input, and availability. Replace the
// accepted output with a scene fact written before any workspot or quest branch
// runs. The rearm hub preserves the scene's normal delay between offers.
private class ApartmentShowerChoices extends ScriptableService {
  private cb func OnLoad() {
    let callbacks = GameInstance.GetCallbackSystem();
    callbacks.RegisterCallback(n"Resource/Loaded", this, n"OnH10")
      .AddTarget(ResourceTarget.Path(r"base\\quest\\minor_quests\\mq000\\scenes\\mq000_01_apartment.scene"));
    callbacks.RegisterCallback(n"Resource/Loaded", this, n"OnNorthside")
      .AddTarget(ResourceTarget.Path(r"dlc\\dlc6_apart\\loc_dlc6_apart_wat_nid\\quest\\scenes\\dlc6_apart_wat_nid_interactions.scene"));
    callbacks.RegisterCallback(n"Resource/Loaded", this, n"OnJapantown")
      .AddTarget(ResourceTarget.Path(r"dlc\\dlc6_apart\\loc_dlc6_apart_wbr_jpn\\quest\\scenes\\dlc6_apart_wbr_jpn_interactions.scene"));
    callbacks.RegisterCallback(n"Resource/Loaded", this, n"OnGlen")
      .AddTarget(ResourceTarget.Path(r"dlc\\dlc6_apart\\loc_dlc6_apart_hey_gle\\quest\\scenes\\dlc6_apart_hey_gle_interactions.scene"));
    callbacks.RegisterCallback(n"Resource/Loaded", this, n"OnCorpoPlaza")
      .AddTarget(ResourceTarget.Path(r"dlc\\dlc6_apart\\loc_dlc6_apart_cct_dtn\\quest\\scenes\\dlc6_apart_cct_dtn_interactions.scene"));
  }

  private cb func OnH10(event: ref<ResourceEvent>) { this.Install(event, n"H10"); }
  private cb func OnNorthside(event: ref<ResourceEvent>) { this.Install(event, n"Northside"); }
  private cb func OnJapantown(event: ref<ResourceEvent>) { this.Install(event, n"Japantown"); }
  private cb func OnGlen(event: ref<ResourceEvent>) { this.Install(event, n"Glen"); }
  private cb func OnCorpoPlaza(event: ref<ResourceEvent>) { this.Install(event, n"CorpoPlaza"); }

  private func Install(event: ref<ResourceEvent>, apartment: CName) {
    let scene = event.GetResource() as scnSceneResource;
    if !IsDefined(scene) || !IsDefined(scene.sceneGraph) || !StandaloneShower.HasAssets() {
      return;
    }
    if this.Rewire(scene.sceneGraph, apartment) {
      Info("Shower", NameToString(apartment) + " standalone choice installed");
    }
  }

  private func Rewire(graph: ref<scnSceneGraph>, apartment: CName) -> Bool {
    let entry: ref<scnChoiceNode>;
    let rearm: ref<scnSceneGraphNode>;
    let leave: ref<scnSectionNode>;
    let next = 1u;
    for node in graph.graph {
      let id = node.nodeId.id;
      if id >= next { next = id + 1u; }
      if id == 47u { entry = node as scnChoiceNode; }
      if id == 179u { rearm = node as scnHubNode; }
      if id == 202u { leave = node as scnSectionNode; }
    }
    if !IsDefined(entry) || !IsDefined(rearm) || !IsDefined(leave) || next > 65535u
      || ArraySize(entry.options) != 1 || !ArrayContains(entry.options[0].iconTagIds, t"ChoiceCaptionParts.ShowerIcon") {
      return false;
    }
    let accepted = -1;
    let i = 0;
    while i < ArraySize(entry.outputSockets) {
      let output = entry.outputSockets[i];
      if Cast<Uint32>(output.stamp.name) == 0u && Cast<Uint32>(output.stamp.ordinal) == 0u {
        for destination in output.destinations {
          if destination.nodeId.id == 51u { accepted = i; }
        }
      }
      i += 1;
    }
    let onward: scnInputSocketId;
    let found = false;
    for output in leave.outputSockets {
      for destination in output.destinations {
        if destination.nodeId.id == 179u {
          onward = destination;
          found = true;
        }
      }
    }
    if accepted < 0 || !found { return false; }

    let fact = StandaloneShower.Fact(apartment);
    let set = new questSetVar_NodeType();
    set.factName = fact;
    set.setExactValue = true;
    set.value = 1;
    let manager = new questFactsDBManagerNodeDefinition();
    manager.id = Cast<Uint16>(next);
    manager.type = set;
    let cut = new questSocketDefinition();
    cut.name = n"CutDestination";
    cut.type = questSocketType.CutDestination;
    let incoming = new questSocketDefinition();
    incoming.name = n"In";
    incoming.type = questSocketType.Input;
    let outgoing = new questSocketDefinition();
    outgoing.name = n"Out";
    outgoing.type = questSocketType.Output;
    ArrayPush(manager.sockets, cut);
    ArrayPush(manager.sockets, incoming);
    ArrayPush(manager.sockets, outgoing);
    let node = new scnQuestNode();
    node.nodeId.id = next;
    node.questNode = manager;
    node.isockMappings = [n"CutDestination", n"In"];
    node.osockMappings = [n"Out"];
    let output = entry.outputSockets[accepted];
    let continuation = output;
    continuation.destinations = [onward];
    node.outputSockets = [continuation];
    let start = onward;
    start.nodeId.id = next;
    start.isockStamp.ordinal = Cast<Uint16>(1u);
    output.destinations = [start];
    entry.outputSockets[accepted] = output;

    let check = new questVarComparison_ConditionType();
    check.factName = fact;
    check.comparisonType = EComparisonType.Equal;
    check.value = 0;
    let condition = new questFactsDBCondition();
    condition.type = check;
    let choice = entry.options[0];
    if IsDefined(choice.questCondition) {
      let both = new questLogicalCondition();
      both.operation = questLogicalOperation.AND;
      both.conditions = [choice.questCondition, condition];
      choice.questCondition = both;
    } else {
      choice.questCondition = condition;
    }
    entry.options[0] = choice;
    ArrayPush(graph.graph, node);
    return true;
  }
}
