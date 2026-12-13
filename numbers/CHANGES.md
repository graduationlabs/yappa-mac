# Changes to the upstream rules

This library is [text-processing-rs](https://github.com/FluidInference/text-processing-rs) 0.3.5 (Apache 2.0),
built with rules from [NVIDIA NeMo-text-processing](https://github.com/NVIDIA/NeMo-text-processing)
(Apache 2.0, commit `1f1263579fe57ba7ed783cad3dddee710fcc5064`) that Yappa has modified. The library's code is
unchanged. Only the spoken-to-written rules for English, Spanish and French differ; German is as released.

| Change | Languages | Why |
| --- | --- | --- |
| Abbreviations off | en, es, fr | "usted" became "Ud.", "no" became "NO", "vers" became "v." |
| Email and web addresses off | en, es | "there at six" became "there@six" |
| Money and fractions off | fr | "un livre" became "1 £" |
| Units only for percent | en, es, fr | "minutes" became "min", "one second" became "1 s" |
| Ordinals only when more than one word | en, es, fr | "first" became "1st" |
| "real" is not a currency | en, es | "one real issue" became "r1 issue" |
| "y" is not part of a number on its own | es | "un perro y una casa" became "un perro 1 casa" |
