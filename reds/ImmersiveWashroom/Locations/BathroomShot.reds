module TransmogEX.Locations

import TransmogEX.Diagnostics.Info

private enum CameraAxis {
  Travel = 0,
  Lift = 1,
  Yaw = 2,
  Pitch = 3
}

private class BathroomShot {
  private let entityID: EntityID;
  private let camera: wref<CameraComponent>;
  private let owner: wref<PlayerPuppet>;
  private let game: GameInstance;
  private let origin: Vector4;
  private let componentUsesWorldPosition: Bool;
  private let aimPoint: Vector4;
  private let initialPosition: Vector4;
  private let lastPosition: Vector4;
  private let visibleAfter: Float;
  private let deleteAt: Float;
  private let requestedAt: Float;
  private let viewHeading: Vector4;
  private let representation: wref<TakeOverControlSystem>;
  private let previousHead: ItemID;
  private let cameraHead: ItemID;
  private let suppliedHead: Bool;
  private let running: Bool;
  private let viewConfirmed: Bool;
  private let declined: Bool;
  private let reclaimed: Bool;
  private let poseHandoffUntil: Float;
  private let initialForward: Vector4;
  private let initialPitch: Float;
  private let yaw: Float;
  private let pitch: Float;
  private let liftDrag: Float;
  private let lookDrag: Vector2;
  private let actions: array<CName>;
  private let held: array<Bool>;
  private let tapped: array<Bool>;
  private let lastInputAt: Float;
  private let loggedInput: Bool;
  private let loggedObstruction: Bool;

  public func Update(player: ref<PlayerPuppet>, enabled: Bool, toilet: Bool, opt poseRoot: Vector4, opt poseFacing: Quaternion,
    opt poseRequested: Bool, opt poseSettled: Bool) {
    if !enabled || !IsDefined(player) || player.IsDead() || player.IsInCombat() {
      this.Close(false);
      this.declined = false;
      return;
    }
    if this.deleteAt > 0.0 {
      this.Close(false);
      return;
    }
    if this.declined {
      return;
    }
    if IsDefined(this.owner) && this.owner != player {
      this.Close(true);
    }
    this.game = player.GetGame();
    let target = poseRoot + new Vector4(0.0, 0.0, toilet ? 1.08 : 1.30, 0.0);
    let now = this.Now();
    let active: Transform;
    if !GameInstance.GetCameraSystem(this.game).GetActiveCameraWorldTransform(active) {
      this.Decline("no active camera transform");
      return;
    }
    let activePosition = Transform.GetPosition(active);
    let entities = GameInstance.GetDynamicEntitySystem();
    if !EntityID.IsDefined(this.entityID) {
      let forward = Quaternion.GetForward(poseFacing);
      forward.Z = 0.0;
      forward.W = 0.0;
      this.viewHeading = Vector4.Length(forward) > 0.05 ? Vector4.Normalize(forward) : player.GetWorldForward();
      let spec = new DynamicEntitySpec();
      spec.templatePath = r"transmogex\\bathroom\\camera.ent";
      spec.position = target;
      spec.orientation = new Quaternion(0.0, 0.0, 0.0, 1.0);
      spec.alwaysSpawned = true;
      spec.active = true;
      this.entityID = entities.CreateEntity(spec);
      this.owner = player;
      this.requestedAt = now;
      if !EntityID.IsDefined(this.entityID) {
        this.Decline("camera entity could not be spawned");
      }
      return;
    }
    if !IsDefined(this.camera) {
      let entity = entities.GetEntity(this.entityID) as GameObject;
      if IsDefined(entity) {
        this.camera = entity.FindComponentByName(n"TXEX_BathroomShot") as CameraComponent;
        this.origin = entity.GetWorldPosition();
      }
      if !IsDefined(this.camera) {
        if now - this.requestedAt > 0.85 {
          this.Decline("camera entity did not attach");
        }
        return;
      }
    }
    if this.running {
      if poseRequested && this.poseHandoffUntil == 0.0 {
        this.poseHandoffUntil = now + 1.0;
        this.visibleAfter = now;
      }
      let componentPosition = Matrix.GetTranslation(this.camera.GetLocalToWorld());
      if this.ViewDistance(this.aimPoint, activePosition) <= 3.0
        && (this.ViewDistance(this.lastPosition, activePosition) <= 0.55
          || toilet && this.ViewDistance(componentPosition, activePosition) <= 0.55) {
        if !this.viewConfirmed {
          this.viewConfirmed = true;
          this.RefreshBody();
          Info("BathroomCamera", "interaction view confirmed");
        }
        if poseSettled {
          this.ShowHints();
        }
      } else if !toilet && !this.componentUsesWorldPosition && !this.viewConfirmed && now >= this.visibleAfter
        && this.ViewDistance(this.lastPosition, componentPosition) > 1.0
        && this.ViewDistance(this.lastPosition - this.origin, componentPosition) <= 0.05 {
        // In the Glen shower, the entity had its authored world transform, but
        // the active component published the local offset as its world position.
        // Use world coordinates for that component for the rest of this shot.
        // The active view still has to reach the intended position to pass.
        this.componentUsesWorldPosition = true;
        this.reclaimed = true;
        this.ApplyShot(this.initialPosition, Vector4.Normalize(this.aimPoint - this.initialPosition));
        this.camera.Activate(0.0, true);
        this.visibleAfter = now + 0.35;
        Info("BathroomCamera", "corrected a camera component reporting its local offset as world position");
      } else if now < this.poseHandoffUntil {
        this.viewConfirmed = false;
        this.RemoveControls();
        if now >= this.visibleAfter {
          // The workspot can switch the active view while this component is still enabled.
          this.UseWorldRenderLayer();
          this.camera.Deactivate(0.0, false);
          this.camera.Activate(0.0, true);
          this.visibleAfter = now + 0.18;
          Info("BathroomCamera", "reasserting the interaction view after workspot camera takeover");
        }
      } else if now >= this.visibleAfter {
        if this.poseHandoffUntil == 0.0 && !this.reclaimed && !this.viewConfirmed {
          this.reclaimed = true;
          this.camera.Activate(0.0, true);
          this.visibleAfter = now + 0.35;
          Info("BathroomCamera", "retrying the interaction camera cut");
        } else {
          this.Decline(s"view mismatch; active (\(activePosition.X), \(activePosition.Y), \(activePosition.Z)), component (\(componentPosition.X), \(componentPosition.Y), \(componentPosition.Z)), origin (\(this.origin.X), \(this.origin.Y), \(this.origin.Z)), target (\(this.aimPoint.X), \(this.aimPoint.Y), \(this.aimPoint.Z))");
        }
      }
      return;
    }
    let position: Vector4;
    let facing = toilet ? this.viewHeading : this.viewHeading * -1.0;
    let right = new Vector4(facing.Y, -facing.X, 0.0, 0.0);
    if !this.FindShot(target, facing, right, toilet, position) {
      this.Decline("no clear camera position");
      return;
    }
    let thirdPerson = player.FindComponentByName(n"tppCamera") as CameraComponent;
    if !IsDefined(thirdPerson) || Vector4.Distance(Matrix.GetTranslation(thirdPerson.GetLocalToWorld()), activePosition) > 0.38 {
      this.representation = GameInstance.GetScriptableSystemsContainer(this.game).Get(n"TakeOverControlSystem") as TakeOverControlSystem;
      if !IsDefined(this.representation) {
        this.Decline("third-person representation is unavailable");
        return;
      }
      this.representation.EnablePlayerTPPRepresenation(true);
      player.QueueEvent(new ActivateTPPRepresentationEvent());
      this.SetBodyFeature(player, true);
      this.EnsureHead(player);
    }
    this.UseWorldRenderLayer();
    this.aimPoint = target;
    this.initialPosition = position;
    let direction = Vector4.Normalize(target - position);
    this.initialForward = Vector4.Normalize(new Vector4(direction.X, direction.Y, 0.0, 0.0));
    this.initialPitch = AsinF(ClampF(direction.Z, -1.0, 1.0));
    this.reclaimed = false;
    this.poseHandoffUntil = 0.0;
    this.yaw = 0.0;
    this.pitch = this.initialPitch;
    this.ApplyShot(position, direction);
    this.camera.Activate(0.0, true);
    this.running = true;
    this.viewConfirmed = false;
    this.visibleAfter = now + 0.35;
    this.lastInputAt = now;
    this.loggedInput = false;
    this.loggedObstruction = false;
    Info("BathroomCamera", "interaction camera cut requested");
  }

  private func ApplyShot(position: Vector4, direction: Vector4) {
    this.lastPosition = position;
    let localPosition = this.componentUsesWorldPosition ? position : position - this.origin;
    localPosition.W = 1.0;
    this.camera.SetLocalPosition(localPosition);
    this.camera.SetLocalOrientation(Quaternion.BuildFromDirectionVector(direction, Vector4.UP()));
    this.camera.SetFOV(61.0);
  }

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    let name = ListenerAction.GetName(action);
    let eventType = ListenerAction.GetType(action);
    if Equals(eventType, gameinputActionType.RELATIVE_CHANGE) {
      return this.OnMouseDelta(name, ListenerAction.GetValue(action), consumer);
    }
    let index = ArrayFindFirst(this.actions, name);
    if index < 0 {
      return false;
    }
    if Equals(eventType, gameinputActionType.BUTTON_RELEASED) {
      let wasHeld = this.held[index];
      this.held[index] = false;
      if wasHeld && this.viewConfirmed && !this.InputBlocked() {
        ListenerActionConsumer.Consume(consumer);
        return true;
      }
      return false;
    }
    if !this.viewConfirmed || this.InputBlocked() || NotEquals(eventType, gameinputActionType.BUTTON_PRESSED) {
      return false;
    }
    this.held[index] = true;
    this.tapped[index] = true;
    ListenerActionConsumer.Consume(consumer);
    return true;
  }

  private func OnMouseDelta(name: CName, value: Float, consumer: ListenerActionConsumer) -> Bool {
    let horizontal = Equals(name, n"TXEX_CameraMouseX");
    if (!horizontal && NotEquals(name, n"TXEX_CameraMouseY")) || !this.viewConfirmed
      || ArraySize(this.actions) == 0 || this.InputBlocked() {
      return false;
    }
    if this.held[5] {
      if horizontal {
        this.lookDrag.X += value;
      } else {
        this.lookDrag.Y += value;
      }
    } else if this.held[4] && !horizontal {
      this.liftDrag += value;
    }
    ListenerActionConsumer.Consume(consumer);
    return true;
  }

  private func InputBlocked() -> Bool {
    let ui = GetAllBlackboardDefs().UI_System;
    let state = GameInstance.GetBlackboardSystem(this.game).Get(ui);
    return GameInstance.GetSystemRequestsHandler().IsGamePaused()
      || IsDefined(state) && state.GetBool(ui.IsInMenu);
  }

  private func ReadButton(index: Int32) -> Float {
    let active = this.held[index] || this.tapped[index];
    this.tapped[index] = false;
    return active ? 1.0 : 0.0;
  }

  public func TickInput(devices: ref<ApartmentDevices>) {
    if !this.running || !this.viewConfirmed || !IsDefined(this.owner) || ArraySize(this.actions) == 0 {
      return;
    }
    let now = this.Now();
    let elapsed = now - this.lastInputAt;
    if elapsed <= 0.0 {
      return;
    }
    this.lastInputAt = now;
    let drag = this.lookDrag;
    let lift = this.liftDrag;
    this.lookDrag = new Vector2(0.0, 0.0);
    this.liftDrag = 0.0;
    if this.InputBlocked() {
      let i = 0;
      while i < ArraySize(this.actions) {
        this.held[i] = false;
        this.tapped[i] = false;
        i += 1;
      }
      return;
    }
    let reset = this.tapped[6];
    this.tapped[6] = false;
    let advance = this.ReadButton(0) - this.ReadButton(1);
    let strafe = this.ReadButton(3) - this.ReadButton(2);
    if advance == 0.0 && strafe == 0.0 && lift == 0.0 && drag.X == 0.0 && drag.Y == 0.0 && !reset {
      return;
    }
    if reset {
      this.yaw = 0.0;
      this.pitch = this.initialPitch;
      this.ApplyShot(this.initialPosition, Vector4.Normalize(this.aimPoint - this.initialPosition));
      this.visibleAfter = now + 0.12;
      return;
    }

    let yaw = devices.TXEX_AdvanceInteractionCamera(EnumInt(CameraAxis.Yaw), this.yaw, drag.X, elapsed);
    let pitch = devices.TXEX_AdvanceInteractionCamera(EnumInt(CameraAxis.Pitch), this.pitch, drag.Y, elapsed);
    let base = this.initialForward;
    let cosine = CosF(yaw);
    let sine = SinF(yaw);
    let forward = new Vector4(base.X * cosine + base.Y * sine, base.Y * cosine - base.X * sine, 0.0, 0.0);
    let right = new Vector4(forward.Y, -forward.X, 0.0, 0.0);
    let direction = forward * CosF(pitch) + Vector4.UP() * SinF(pitch);
    let speed = devices.TXEX_AdvanceInteractionCamera(EnumInt(CameraAxis.Travel), 0.0, 1.0, elapsed);
    let planar = forward * advance + right * strafe;
    let offset = planar * (speed / MaxF(1.0, Vector4.Length(planar)));
    offset.Z = devices.TXEX_AdvanceInteractionCamera(EnumInt(CameraAxis.Lift), 0.0, lift, elapsed);
    let position = this.lastPosition + offset;
    if !(this.ViewDistance(this.aimPoint, position) <= 2.80 && Vector4.Length(offset) <= 0.35) {
      position = this.lastPosition;
    } else if Vector4.Length(offset) > 0.0 && !this.HasTravelClearance(position, offset) {
      position = this.lastPosition;
      if !this.loggedObstruction {
        this.loggedObstruction = true;
        Info("BathroomCamera", "camera movement stopped by room geometry");
      }
    }
    if this.ViewDistance(this.lastPosition, position) == 0.0 && yaw == this.yaw && pitch == this.pitch {
      return;
    }
    this.yaw = yaw;
    this.pitch = pitch;
    this.ApplyShot(position, direction);
    this.visibleAfter = now + 0.12;
    if !this.loggedInput {
      this.loggedInput = true;
      Info("BathroomCamera", s"applied an Interaction Camera game action; position (\(position.X), \(position.Y), \(position.Z))");
    }
  }

  private func HasTravelClearance(position: Vector4, offset: Vector4) -> Bool {
    let spatial = GameInstance.GetSpatialQueriesSystem(this.game);
    let trace: TraceResult;
    let forward = Vector4.Normalize(offset);
    let edge = position + forward * 0.10;
    let right = new Vector4(forward.Y, -forward.X, 0.0, 0.0) * 0.10;
    let up = new Vector4(0.0, 0.0, 0.10, 0.0);
    return !spatial.SyncRaycastByCollisionGroup(this.lastPosition, edge, n"Static", trace, true, false)
      && !spatial.SyncRaycastByCollisionGroup(this.lastPosition + right, edge + right, n"Static", trace, true, false)
      && !spatial.SyncRaycastByCollisionGroup(this.lastPosition - right, edge - right, n"Static", trace, true, false)
      && !spatial.SyncRaycastByCollisionGroup(this.lastPosition + up, edge + up, n"Static", trace, true, false);
  }
  private func UseWorldRenderLayer() {
    if StatusEffectSystem.ObjectHasStatusEffectWithTag(this.owner, n"Cyberspace")
      || StatusEffectSystem.ObjectHasStatusEffectWithTag(this.owner, n"CyberspacePresence") {
      return;
    }
    let render = new questRenderFxManagerNodeDefinition();
    let layer = new questSetRenderLayer_NodeType();
    layer.renderSceneLayer = RenderSceneLayer.Default;
    render.type = layer;
    GameInstance.GetQuestsSystem(this.game).ExecuteNode(render);
  }

  private func SetBodyFeature(player: ref<PlayerPuppet>, enabled: Bool) {
    let feature = new gameAnimFeature_TPPRepresentation();
    feature.IsActive = enabled;
    AnimationControllerComponent.ApplyFeature(player, n"TPPRepresentation", feature);
  }

  public func RefreshBody(opt seatSettled: Bool) {
    if this.running && IsDefined(this.owner) && IsDefined(this.representation) {
      if seatSettled {
        this.representation.EnablePlayerTPPRepresenation(true);
        this.EnsureHead(this.owner);
      }
      this.SetBodyFeature(this.owner, true);
    }
  }

  private func EnsureHead(player: ref<PlayerPuppet>) {
    let tx = GameInstance.GetTransactionSystem(this.game);
    let slot = t"AttachmentSlots.TppHead";
    let current = tx.GetItemInSlot(player, slot);
    if IsDefined(current) {
      if NotEquals(ItemID.GetTDBID(current.GetItemID()), t"Items.PlayerFppHead") {
        return;
      }
      this.previousHead = current.GetItemID();
    }
    let record = Equals(player.GetResolvedGenderName(), n"Male") ? t"Items.PlayerMaTppHead" : t"Items.PlayerWaTppHead";
    let head = ItemID.CreateQuery(record);
    let supplied = !tx.HasItem(player, head);
    if supplied {
      tx.GiveItem(player, head, 1);
      if !tx.HasItem(player, head) {
        return;
      }
    }
    this.cameraHead = head;
    this.suppliedHead = this.suppliedHead || supplied;
    if IsDefined(current) && !tx.RemoveItemFromSlot(player, slot) {
      return;
    }
    if !tx.AddItemToSlot(player, slot, head) {
      this.RestoreHead(player);
      this.cameraHead = new ItemID();
    }
  }

  private func RestoreHead(player: ref<PlayerPuppet>) {
    if !ItemID.IsValid(this.cameraHead) {
      return;
    }
    let tx = GameInstance.GetTransactionSystem(this.game);
    let slot = t"AttachmentSlots.TppHead";
    let current = tx.GetItemInSlot(player, slot);
    if IsDefined(current) && Equals(ItemID.GetTDBID(current.GetItemID()), ItemID.GetTDBID(this.cameraHead)) {
      tx.RemoveItemFromSlot(player, slot);
      current = tx.GetItemInSlot(player, slot);
    }
    if !IsDefined(current) && ItemID.IsValid(this.previousHead) && tx.HasItem(player, this.previousHead) {
      tx.AddItemToSlot(player, slot, this.previousHead);
    }
    if this.suppliedHead && (!IsDefined(current) || NotEquals(ItemID.GetTDBID(current.GetItemID()), ItemID.GetTDBID(this.cameraHead))) {
      tx.RemoveItem(player, this.cameraHead, 1);
    }
  }

  private func ShowHints() {
    if ArraySize(this.actions) != 0 {
      return;
    }
    this.actions = [n"TXEX_CameraForward", n"TXEX_CameraBack", n"TXEX_CameraLeft", n"TXEX_CameraRight",
      n"TXEX_CameraLiftDrag", n"TXEX_CameraLookDrag", n"TXEX_CameraReset"];
    let labels = ["Forward", "Back", "Strafe left", "Strafe right", "Drag to raise or lower", "Drag to look", "Reset camera"];
    this.owner.RegisterInputListener(this, n"TXEX_CameraMouseX");
    this.owner.RegisterInputListener(this, n"TXEX_CameraMouseY");
    let ui = GameInstance.GetUISystem(this.game);
    let index = 0;
    while index < ArraySize(this.actions) {
      let action = this.actions[index];
      this.owner.RegisterInputListener(this, action);
      ArrayPush(this.held, false);
      ArrayPush(this.tapped, false);
      let hint = new UpdateInputHintEvent();
      hint.show = true;
      hint.targetHintContainer = n"GameplayInputHelper";
      hint.data.source = n"TXEX_InteractionCamera";
      hint.data.action = action;
      hint.data.localizedLabel = labels[index];
      hint.data.sortingPriority = 60 + index;
      ui.QueueEvent(hint);
      index += 1;
    }
  }

  private func RemoveControls() {
    if ArraySize(this.actions) == 0 {
      return;
    }
    if IsDefined(this.owner) {
      this.owner.UnregisterInputListener(this);
    }
    let event = new DeleteInputHintBySourceEvent();
    event.targetHintContainer = n"GameplayInputHelper";
    event.source = n"TXEX_InteractionCamera";
    GameInstance.GetUISystem(this.game).QueueEvent(event);
    ArrayClear(this.actions);
    ArrayClear(this.held);
    ArrayClear(this.tapped);
    this.lookDrag = new Vector2(0.0, 0.0);
    this.liftDrag = 0.0;
  }

  private func Now() -> Float = EngineTime.ToFloat(GameInstance.GetSimTime(this.game));

  public func HasEntity() -> Bool = EntityID.IsDefined(this.entityID);

  public func Ready() -> Bool = this.declined || this.running && this.viewConfirmed;

  public func Failed() -> Bool = this.declined;

  private func ViewDistance(first: Vector4, second: Vector4) -> Float {
    let delta = first - second;
    delta.W = 0.0;
    return Vector4.Length(delta);
  }

  private func FindShot(target: Vector4, forward: Vector4, right: Vector4, toilet: Bool, out position: Vector4) -> Bool {
    let distances = toilet ? [0.80, 0.65, 1.00, 1.25] : [1.25, 0.95, 0.80, 0.65];
    for angle in [0.0, 0.14, -0.14, 0.28, -0.28] {
      let direction = forward * CosF(angle) + right * SinF(angle);
      let shoulder = new Vector4(direction.Y, -direction.X, 0.0, 0.0);
      for distance in distances {
        position = target + direction * distance + new Vector4(0.0, 0.0, distance * 0.27, 0.0);
        if this.HasClearView(target, shoulder, position) {
          return true;
        }
      }
    }
    return false;
  }

  private func HasClearView(target: Vector4, right: Vector4, position: Vector4) -> Bool {
    let spatial = GameInstance.GetSpatialQueriesSystem(this.game);
    let hit: TraceResult;
    let shoulder = right * 0.12;
    let clearance = Vector4.Normalize(position - target) * 0.12;
    return !spatial.SyncRaycastByCollisionGroup(target, position + clearance, n"Static", hit, true, false)
      && !spatial.SyncRaycastByCollisionGroup(target + shoulder, position + shoulder + clearance, n"Static", hit, true, false)
      && !spatial.SyncRaycastByCollisionGroup(target - shoulder, position - shoulder + clearance, n"Static", hit, true, false);
  }

  private func Decline(reason: String) {
    this.declined = true;
    this.Close(false);
    Info("BathroomCamera", reason);
  }

  public func Close(immediate: Bool) {
    this.RemoveControls();
    if this.running && IsDefined(this.camera) {
      this.camera.Deactivate(immediate ? 0.0 : 0.25, false);
      this.deleteAt = immediate ? 0.0 : this.Now() + 0.35;
      Info("BathroomCamera", "standalone bathroom view released");
    }
    this.running = false;
    this.viewConfirmed = false;
    if EntityID.IsDefined(this.entityID) && (immediate || this.deleteAt == 0.0 || this.Now() >= this.deleteAt) {
      if IsDefined(this.representation) {
        let active: Transform;
        let thirdPerson: ref<CameraComponent>;
        if IsDefined(this.owner) {
          thirdPerson = this.owner.FindComponentByName(n"tppCamera") as CameraComponent;
        }
        if !IsDefined(thirdPerson) || !GameInstance.GetCameraSystem(this.game).GetActiveCameraWorldTransform(active)
          || Vector4.Distance(Matrix.GetTranslation(thirdPerson.GetLocalToWorld()), Transform.GetPosition(active)) > 0.38 {
          this.representation.EnablePlayerTPPRepresenation(false);
          if IsDefined(this.owner) {
            this.SetBodyFeature(this.owner, false);
            this.RestoreHead(this.owner);
          }
        }
        this.representation = null;
      }
      GameInstance.GetDynamicEntitySystem().DeleteEntity(this.entityID);
      this.entityID = new EntityID();
      this.deleteAt = 0.0;
      this.owner = null;
      this.camera = null;
      this.cameraHead = new ItemID();
      this.previousHead = new ItemID();
      this.suppliedHead = false;
    }
  }
}
