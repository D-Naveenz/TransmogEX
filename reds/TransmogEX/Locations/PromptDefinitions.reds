module TransmogEX.Locations

public class PromptActionSelected extends Event {
  public let definition: TweakDBID;
  public let action: CName;
  public let location: ref<LocationInfo>;
}

@addMethod(PlayerPuppet)
protected cb func OnTransmogEXPromptActionSelected(event: ref<PromptActionSelected>) -> Bool {
  return IsDefined(event) && IsNameValid(event.action);
}

private class PromptDefinition {
  public let id: TweakDBID;
  public let owner: CName;
  public let group: CName;
  public let key: CName;
  public let action: CName;
  public let label: String;
  public let icon: TweakDBID;
  public let important: Bool;
  public let used: Bool;
  public let node: CName;
  public let position: Vector3;

  public static func Load() -> array<ref<PromptDefinition>> {
    let result: array<ref<PromptDefinition>>;
    let seen: array<TweakDBID>;
    for id in FromVariant<array<TweakDBID>>(TweakDBInterface.GetFlat(t"TransmogEX.PromptV1.rows")) {
      if !ArrayContains(seen, id) {
        ArrayPush(seen, id);
        let row = new PromptDefinition();
        row.id = id;
        row.owner = TweakDBInterface.GetCName(id + t".owner", n"TXEX");
        row.group = TweakDBInterface.GetCName(id + t".group", n"");
        row.key = TweakDBInterface.GetCName(id + t".location", n"");
        row.action = TweakDBInterface.GetCName(id + t".action", n"");
        row.label = FromVariant<String>(TweakDBInterface.GetFlat(id + t".label"));
        row.icon = FromVariant<TweakDBID>(TweakDBInterface.GetFlat(id + t".icon"));
        row.important = TweakDBInterface.GetBool(id + t".important", false);
        row.node = TweakDBInterface.GetCName(id + t".node", n"");
        row.position = FromVariant<Vector3>(TweakDBInterface.GetFlat(id + t".position"));
        if IsNameValid(row.owner) && IsNameValid(row.group) && IsNameValid(row.key)
          && IsNameValid(row.action) && StrLen(row.label) > 0 && StrLen(row.label) <= 80 {
          ArrayPush(result, row);
        }
      }
    }
    return result;
  }

  public func Matches(fixture: ref<LocationInfo>) -> Bool =
    Equals(this.owner, fixture.owner) && Equals(this.group, fixture.group) && Equals(this.key, fixture.key);

  public func ResolveLocation(locations: ref<LocationSystem>) -> ref<LocationInfo> {
    let existing = locations.GetLocation(this.owner, this.group, this.key);
    if IsDefined(existing) {
      return existing;
    }
    let distance = this.position.X * this.position.X + this.position.Y * this.position.Y
      + this.position.Z * this.position.Z;
    if !(distance > 0.0 && distance < 400000000.0) {
      return null;
    }
    let location = new LocationInfo();
    location.owner = this.owner;
    location.group = this.group;
    location.key = this.key;
    location.node = this.node;
    location.position = new Vector4(this.position.X, this.position.Y, this.position.Z, 1.0);
    location.orientation = new Quaternion(0.0, 0.0, 0.0, 1.0);
    location.prompt = LocationAnchor.Make(1, location.position, location.orientation);
    location.animation = LocationAnchor.Make(1, location.position, location.orientation);
    locations.ResolveLiveFixture(location);
    return location;
  }

  public func Select(player: ref<PlayerPuppet>, location: ref<LocationInfo>) {
    let event = new PromptActionSelected();
    event.definition = this.id;
    event.action = this.action;
    event.location = location;
    this.used = true;
    player.QueueEvent(event);
  }
}
