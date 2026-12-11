# Third-party model notice

This application bundles Apple's Core ML conversion of Depth Anything V2 Small for local monocular depth estimation.

- Upstream project: https://github.com/DepthAnything/Depth-Anything-V2
- Apple Core ML model: https://developer.apple.com/machine-learning/models/
- Model package: `DepthAnythingV2SmallF16.mlpackage`
- Model license: Apache License 2.0; see `DEPTH_ANYTHING_V2_LICENSE.txt`.
- The model is used to estimate a relative depth map. This application adds its own Core Image parallax renderer and does not bundle DepthFlow or copy its rendering code.

The model estimates depth from one image and can misclassify transparent, reflective, thin, or overlapping objects. The resulting effect is a subtle 2.5D animation, not a complete 3D reconstruction.
