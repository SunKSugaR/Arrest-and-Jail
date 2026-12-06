`launcher.questphase` is the original v1 phase resource from the shipped 0.4.2 Vortex package, retained for saved depot-path references. It was extracted with WolvenKit and copied byte for byte. SHA-256: `86cd06b406e80d3fb4a2c9071ffbbd36f0113104b158a39ee7ec9c657f7b5e26`.

The build copies it to its original depot path, but the ArchiveXL configuration injects only `launcher_v2`. Do not add v1 back to the injection list or replace this compatibility file with the current active graph.
