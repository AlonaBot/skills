#!/bin/sh
# release.sh 把每个技能打成一个 zip，并从 CHANGELOG.md 取出本版本的发布说明。
# 用法：sh scripts/release.sh v0.1.0
# 输出：dist/ 下的 <技能名>.zip 与 notes.md。压缩包取自当前提交，不含未提交的改动。
set -eu

cd "$(git rev-parse --show-toplevel)"

tag=${1:?usage: sh scripts/release.sh v0.1.0}
version=${tag#v}
if [ "$tag" = "$version" ]; then
	printf 'tag %s must start with v\n' "$tag" >&2
	exit 1
fi

rm -rf dist
mkdir dist

# 取出「## [版本]」到下一个二级标题之间的内容。
section=$(awk -v heading="## [$version]" '
	index($0, heading) == 1 { found = 1; next }
	found && /^## / { exit }
	found { print }
' CHANGELOG.md)
if [ -z "$section" ]; then
	printf 'CHANGELOG.md has no entries for %s\n' "$version" >&2
	exit 1
fi
printf '适用 AlonaBot %s。\n%s\n' "$(cat VERSION)" "$section" >dist/notes.md

for skill in skills/*/; do
	name=$(basename "$skill")
	git archive --format=zip --prefix="$name/" --output="dist/$name.zip" "HEAD:skills/$name"
done
