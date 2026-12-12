#!/bin/bash
# 스와이프 펄스 전용 웹 엔진(내보내기 템플릿) 빌드.
# 게임이 쓰지 않는 엔진 기능(물리·길찾기·XR·고급 GUI·안 쓰는 모듈과 클래스)을 빼서 wasm 크기를 줄인다.
# 사용: GODOT_SRC=godot소스폴더 bash tools/web_engine/build_template.sh 출력.zip
#   CHECK_LINUX=1 이면 같은 설정으로 창 없는 리눅스 실행 파일을 만든다(출력 경로에 실행 파일).
#   덜어낸 엔진에서 게임 자동 테스트가 도는지 확인할 때 쓴다: GODOT=그파일 bash tests/run_tests.sh
#   - Godot 소스는 project.godot과 같은 버전 태그(지금 4.7.2-stable)여야 한다.
#   - Emscripten은 그 버전 공식 빌드와 같은 4.0.11 (emsdk activate 뒤 emcc가 PATH에 있어야 함).
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
out="${1:?출력 zip 경로를 주세요}"
src="${GODOT_SRC:?GODOT_SRC에 Godot 소스 폴더를 주세요}"
jobs="${JOBS:-$(nproc)}"

# 꺼도 되는 모듈: 게임은 소리(ogg·vorbis), 글꼴(freetype·기본 글자 서버), GDScript, 그림 읽기(webp)만 쓴다.
# svg는 켜 둔다: 실행할 때 탭 아이콘(res://icon.svg)을 읽는다. brotli도 켜 둔다: 엔진 기본 글꼴(woff2)을 풀 때 쓴다(성능 표시 글자).
modules_off=(
	astcenc basis_universal bcdec betsy bmp camera csg cvtt dds enet etcpak fbx glslang gltf
	godot_physics_2d godot_physics_3d gridmap hdr interactive_music jolt_physics jpg jsonrpc ktx
	lightmapper_rd mbedtls meshoptimizer mobile_vr mp3 msdfgen multiplayer navigation_2d navigation_3d
	noise objectdb_profiler openxr raycast regex text_server_adv theora tinyexr tga upnp vhacd
	visual_shader webrtc websocket webxr xatlas_unwrap zip
)
args=(
	platform=web target=template_release threads=no arch=wasm32
	production=yes lto=full optimize=size
	deprecated=no minizip=no
	disable_physics_2d=yes disable_physics_3d=yes disable_navigation_2d=yes disable_navigation_3d=yes
	disable_xr=yes disable_advanced_gui=yes
	module_text_server_fb_enabled=yes
	build_profile="$here/swipe_pulse.build"
)
for m in "${modules_off[@]}"; do args+=("module_${m}_enabled=no"); done

if [ "${CHECK_LINUX:-0}" = 1 ]; then
	# 웹 전용 설정을 리눅스용으로 바꾸고, 화면·소리 장치 없이(테스트용) 빨리 빌드한다. 테스트가 --path와 RegEx(테스트 파일만 씀)를 쓰므로 둘 다 켠다
	args=("${args[@]/platform=web/platform=linuxbsd}")
	args=("${args[@]/arch=wasm32/arch=x86_64}")
	args=("${args[@]/lto=full/lto=none}")
	args=("${args[@]/threads=no/threads=yes}")
	args+=(module_regex_enabled=yes disable_path_overrides=no x11=no wayland=no vulkan=no opengl3=no alsa=no pulseaudio=no dbus=no speechd=no fontconfig=no udev=no)
	(cd "$src" && scons -j"$jobs" "${args[@]}")
	cp "$src/bin/godot.linuxbsd.template_release.x86_64" "$out"
else
	# 앱인토스 검수(밖에서 받은 코드 실행 금지) 때문에 엔진 JS의 eval을 뺀다 (v0.13.0)
	python3 "$here/no_eval.py" "$src"
	(cd "$src" && scons -j"$jobs" "${args[@]}")
	cp "$src/bin/godot.web.template_release.wasm32.nothreads.zip" "$out"
fi
echo "만듦: $out"
