module TransmogEX.Locations

import TransmogEX.Diagnostics.Info

private class ToiletCamera {
  private let camera: wref<FPPCameraComponent>;
  private let pitchMin: Float;
  private let pitchMax: Float;
  private let yawLeft: Float;
  private let yawRight: Float;

  public func Open(player: ref<PlayerPuppet>) {
    let component = player.GetFPPCameraComponent();
    if !IsDefined(component) {
      return;
    }
    this.camera = component;
    this.pitchMin = component.pitchMin;
    this.pitchMax = component.pitchMax;
    this.yawLeft = component.yawMaxLeft;
    this.yawRight = component.yawMaxRight;
    component.pitchMin = -85.0;
    component.pitchMax = 85.0;
    component.yawMaxLeft = 360.0;
    component.yawMaxRight = -360.0;
    Info("Toilet", s"opened seated camera travel; previous yaw \(this.yawLeft)/\(this.yawRight), pitch \(this.pitchMin)/\(this.pitchMax)");
  }

  public func Close() {
    let component = this.camera;
    this.camera = null;
    if !IsDefined(component) {
      return;
    }
    // The workspot or another camera controller can apply a new profile before cleanup.
    if component.pitchMin == -85.0 {
      component.pitchMin = this.pitchMin;
    }
    if component.pitchMax == 85.0 {
      component.pitchMax = this.pitchMax;
    }
    if component.yawMaxLeft == 360.0 {
      component.yawMaxLeft = this.yawLeft;
    }
    if component.yawMaxRight == -360.0 {
      component.yawMaxRight = this.yawRight;
    }
    Info("Toilet", "released seated camera limits");
  }
}
