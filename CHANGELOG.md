## [0.6.1](https://gitlab.com/kitaah/pme/compare/v0.6.0...v0.6.1) (2026-12-09)

### Bug Fixes

* keep the access token out of the k6 summary export ([479ab01](https://gitlab.com/kitaah/pme/commit/479ab016b19dcb49870f93f7adc180f197287c09))

## [0.6.0](https://gitlab.com/kitaah/pme/compare/v0.5.0...v0.6.0) (2026-12-09)

### Features

* add scaling and availability test (make charge, make vm-charge) ([328bc01](https://gitlab.com/kitaah/pme/commit/328bc012e6a4e449bc6309de8e3b66f19c045675))

### Bug Fixes

* wait for per-pod metrics before the load and stop k6 after the pod loss ([0ec891b](https://gitlab.com/kitaah/pme/commit/0ec891b2f83dcb7a58251fd289476532ad7a9eba))

## [0.5.0](https://gitlab.com/kitaah/pme/compare/v0.4.0...v0.5.0) (2026-12-08)

### Features

* add make k9s and vm-k9s, install k9s on the VM with Ansible ([4c94686](https://gitlab.com/kitaah/pme/commit/4c94686b4a1619d6c6d76fbc0d0136ab435bf2c7))
* add vm-hpa to follow the autoscaling on the VM ([e180293](https://gitlab.com/kitaah/pme/commit/e18029331e3b4be5ed644df7cb3ff712b432ff4f))

### Bug Fixes

* name integration tests after acceptance criteria and cover 401/403, 415 and status ([bb03962](https://gitlab.com/kitaah/pme/commit/bb0396227e06dd593816171433423a982ecfb817))
* verify photo storage against a real Garage container ([84a414b](https://gitlab.com/kitaah/pme/commit/84a414b6e9c5600071b995d47720a36eef70abb2))

## [0.4.0](https://gitlab.com/kitaah/pme/compare/v0.3.0...v0.4.0) (2026-12-03)

### Features

* **ci:** scan the third-party images of the manifests with Trivy ([9e72e4e](https://gitlab.com/kitaah/pme/commit/9e72e4ef10e5b6e7066d8eac1f929a2b5bcbb685))

### Bug Fixes

* **ci:** apply the third-party Trivy ignore file in the convert step ([49102dc](https://gitlab.com/kitaah/pme/commit/49102dc68bb4dbb34fe4423f379bcf1ca7bf9598))
* **ci:** read the third-party images with find for the BusyBox grep ([f675494](https://gitlab.com/kitaah/pme/commit/f675494dad78190ffb48b171cfeae997fb23e010))
* **ci:** restore the exporter, brotli and gosu Trivy exceptions, drop the Keycloak one ([925cc25](https://gitlab.com/kitaah/pme/commit/925cc250020d831fd81931f2590230ab41a5af24))

## [0.3.0](https://gitlab.com/kitaah/pme/compare/v0.2.0...v0.3.0) (2026-12-02)

### Features

* **ansible:** add make vm-create and vm-destroy to manage the VM with Terraform ([71061fa](https://gitlab.com/kitaah/pme/commit/71061fa682079f13f35b090acca62db59a13a5b0))

## [0.2.0](https://gitlab.com/kitaah/pme/compare/v0.1.0...v0.2.0) (2026-12-02)

### Features

* **ansible:** add make vm-tunnel-stop to close the VM tunnel ([396ddc6](https://gitlab.com/kitaah/pme/commit/396ddc66617261316942983bc021b421e1628e08))
* **ansible:** add make vm-tunnel-stop to close the VM tunnel ([f080406](https://gitlab.com/kitaah/pme/commit/f0804065d10c3d86d330e4a812cbe394ccc97808))
* **ansible:** generate the inventory from libvirt with make vm-inventaire ([75cb790](https://gitlab.com/kitaah/pme/commit/75cb7909b52bc42e48e40883c790cb9c72dc350c))
* **k8s:** give the member role to every new account by default ([89444bb](https://gitlab.com/kitaah/pme/commit/89444bb7d96f45a51d95952fe33a6e0afc5332f3))

### Bug Fixes

* **ansible:** wait for the VM to stop and warn when the cluster is not ready ([d237ce4](https://gitlab.com/kitaah/pme/commit/d237ce410091d7746f5cdcb7d0822fa01d9e5371))
* **ci:** fix cosign signing in sign:images job ([3b71353](https://gitlab.com/kitaah/pme/commit/3b7135322d6c40216683fa19e5b6bb44307244ea))
* **ci:** fix cosign signing in sign:images job ([cd203cf](https://gitlab.com/kitaah/pme/commit/cd203cf1c8a5a4c47b5ccddb178232218a5291b7))
* **ci:** fix pipeline failures and refresh Alpine packages daily ([683543a](https://gitlab.com/kitaah/pme/commit/683543a7bcacb8130130c50af823c2e2c7a24e07))
* **k8s:** declare the standard realm roles used by the default role ([8d65022](https://gitlab.com/kitaah/pme/commit/8d65022700961e1907ea099df8f9bd44bdacd9c2))
