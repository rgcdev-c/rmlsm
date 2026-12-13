{{flutter_js}}
{{flutter_build_config}}

// Web Push owns the "/" service-worker scope. Flutter's asset-caching worker
// (deprecated upstream) only re-registers when a registration already exists,
// so enabling notifications would otherwise get silently replaced on the next
// load. Leaving it off also means students always run the freshly deployed
// build instead of a cached one.
_flutter.loader.load({ serviceWorkerSettings: null });
