# syntax=docker/dockerfile:1
# Builds the number converter for Apple Silicon: NeMo's rules, trimmed by trim.py, inside text-processing-rs.
# Run through build.sh.

FROM --platform=linux/amd64 python:3.11-slim AS rules
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends build-essential >/dev/null \
 && pip install --quiet --no-cache-dir nemo_text_processing==1.1.0
ADD --checksum=sha256:b06176d07e069785433b83dc9abb3f3c955e5a34d9b3a93a563d2b8f05fb5585 \
    https://github.com/FluidInference/text-processing-rs/archive/refs/tags/v0.3.5.tar.gz /download/library.tar.gz
# The commit of NeMo-text-processing that the library's released rules come from.
ADD --checksum=sha256:9f3d9adc22ea627db6b0ffb6d1b29f499bbad5ac9d1cb92fe181dd1ebe243e49 \
    https://github.com/NVIDIA/NeMo-text-processing/archive/1f1263579fe57ba7ed783cad3dddee710fcc5064.tar.gz /download/nemo.tar.gz
RUN mkdir /library /nemo \
 && tar -xzf /download/library.tar.gz -C /library --strip-components=1 \
 && tar -xzf /download/nemo.tar.gz -C /nemo --strip-components=1
COPY trim.py /trim.py
# German is used as released.
RUN python /trim.py /nemo && for lang in en es fr; do \
      PYTHONPATH=/nemo python -P /library/scripts/export_nemo_grammars.py \
        --mode itn --lang $lang --out /library/grammars/$lang --cache-dir /tmp/cache-$lang > /tmp/export.log 2>&1 \
      || { tail -20 /tmp/export.log; exit 1; }; \
    done

FROM rust:1.100.1 AS build
RUN rustup target add aarch64-apple-darwin
COPY --from=rules /library /library
WORKDIR /library
# A static library is only an archive of object files, so no Apple linker or SDK is needed here.
RUN cargo rustc --locked --release --target aarch64-apple-darwin --features ffi,fst-engine --lib --crate-type staticlib \
 && mkdir -p /out/include/CYappaNumbers /out/licences \
 && cp target/aarch64-apple-darwin/release/libtext_processing_rs.a /out/ \
 && cp swift/include/CNemoTextProcessing/nemo_text_processing.h /out/include/CYappaNumbers/ \
 && printf 'module CYappaNumbers {\n    header "nemo_text_processing.h"\n    export *\n}\n' \
      > /out/include/CYappaNumbers/module.modulemap \
 && cp LICENSE /out/licences/text-processing-rs-LICENSE \
 && cp NOTICE /out/licences/text-processing-rs-NOTICE \
 && cp THIRD-PARTY-LICENSES.md /out/licences/text-processing-rs-THIRD-PARTY-LICENSES.md
COPY --from=rules /nemo/LICENSE /out/licences/NeMo-text-processing-LICENSE
COPY CHANGES.md /out/licences/CHANGES.md

FROM scratch
COPY --from=build /out /
