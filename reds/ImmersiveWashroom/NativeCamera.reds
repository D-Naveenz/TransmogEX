// Immersive Washroom registers this method on the game's ScriptableSystem.
// The calculation returns a scalar step. The caller still owns the active view
// and checks collisions before changing the camera transform.
@addMethod(ScriptableSystem)
public native func TXEX_AdvanceInteractionCamera(axis: Int32, current: Float, direction: Float, elapsed: Float) -> Float;
