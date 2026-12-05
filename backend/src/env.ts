export type HyperdriveBinding = {
  connectionString: string;
};

export type AppBindings = {
  HYPERDRIVE?: HyperdriveBinding;
};

export type AppEnvironment = {
  Bindings: AppBindings;
};
