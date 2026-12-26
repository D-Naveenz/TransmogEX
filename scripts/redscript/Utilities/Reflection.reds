module TransmogEX.Utilities

public func ReadScriptableField(object: ref<IScriptable>, field: CName) -> Variant {
  let owner = ToVariant(object);
  let type = Reflection.GetClassOf(owner, true);
  if IsDefined(type) {
    let property = type.GetProperty(field);
    if IsDefined(property) {
      return property.GetValue(owner);
    }
  }
  return ToVariant(null);
}