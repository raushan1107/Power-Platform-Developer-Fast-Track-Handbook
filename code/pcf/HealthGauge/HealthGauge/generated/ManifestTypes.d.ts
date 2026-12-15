/*
*This is auto generated from the ControlManifest.Input.xml file
*/

// Define IInputs and IOutputs Type. They should match with ControlManifest.
export interface IInputs {
    healthScore: ComponentFramework.PropertyTypes.WholeNumberProperty;
    warningThreshold: ComponentFramework.PropertyTypes.WholeNumberProperty;
    criticalThreshold: ComponentFramework.PropertyTypes.WholeNumberProperty;
    allowEdit: ComponentFramework.PropertyTypes.EnumProperty<"yes" | "no">;
}
export interface IOutputs {
    healthScore?: number;
}
