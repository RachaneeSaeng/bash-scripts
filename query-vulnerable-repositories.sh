#!/bin/bash

ORG="RachaneeSaeng"

# Choose scan mode: "full" for package+version, "name" for package name only
SCAN_MODE="name"

# npm packages and versions
declare -A packages
packages["ansi-styles"]="6.2.2"
packages["debug"]="4.4.2"
packages["chalk"]="5.6.1"
packages["supports-color"]="10.2.1"
packages["strip-ansi"]="7.1.1"
packages["ansi-regex"]="6.2.1"
packages["wrap-ansi"]="9.0.1"
packages["color-convert"]="3.1.1"
packages["color-name"]="2.0.1"
packages["is-arrayish"]="0.3.3"
packages["slice-ansi"]="7.1.1"
packages["color"]="5.0.1"
packages["color-string"]="2.1.1"
packages["simple-swizzle"]="0.2.3"
packages["supports-hyperlinks"]="4.1.1"
packages["has-ansi"]="6.0.1"
packages["chalk-template"]="1.1.1"
packages["backslash"]="0.2.1"

CURSOR=""
HAS_NEXT=true

while [ "$HAS_NEXT" == "true" ]; do
  if [ -z "$CURSOR" ]; then
    AFTER=""
  else
    AFTER=", after: \"$CURSOR\""
  fi

    RESPONSE=$(gh api graphql -f query="query {
        organization(login: \"$ORG\") {
        repositories(first: 20$AFTER) {
            nodes {
                nameWithOwner
                languages(first: 10) {
                    nodes {
                    name
                    }
                }
            }
            pageInfo {
                hasNextPage
                endCursor
            }
        }
        }
    }")

  # Filter repos that have JavaScript or TypeScript and not starting with "Comm"
  echo "$RESPONSE" \
    | jq -r '
        .data.organization.repositories.nodes[]
        | select(any(.languages.nodes[]?.name; . == "JavaScript" or . == "TypeScript"))
        | .nameWithOwner
      ' \
    | grep -Ev '^react' \
    | sort -u \
    | while read -r repo; do
        echo "🔍 Scanning $repo..."

        # branches=$(gh api repos/$repo/branches --jq '
        #         .[].name
        #         | select(
        #             . == "main"
        #             or . == "master"
        #             or . == "staging"
        #             or startswith("hotfix")
        #             or startswith("release")
        #             )
        #         ')

        # branches=("main" "master" "staging")

        # for branch in "${branches[@]}"; do
        #     echo "  🌿 Branch: $branch"

        #     # sha=$(gh api repos/$repo/branches/$branch --jq '.commit.sha') 
        #     sha=$(gh api repos/$repo/branches/$branch --jq '.commit.sha' 2>/dev/null || true)

        #     if [ -z "$sha" ]; then
        #         echo "Branch $branch not found in $repo, skipping..."
        #         continue
        #     fi

        #     tree=$(gh api repos/$repo/git/trees/$sha?recursive=1)

        #     echo "$tree" | jq -c '.tree[] | select(.path | test("(package-lock\\.json|pnpm-lock\\.yaml|yarn\\.lock)$"))' | while read -r file; do
        #         path=$(echo "$file" | jq -r '.path')
        #         blob_sha=$(echo "$file" | jq -r '.sha')
        #         # echo "    📄 Found lock file: $path"

        #         content=$(gh api repos/$repo/git/blobs/$blob_sha | jq -r '.content' | base64 --decode)

        #         if [[ "$SCAN_MODE" == "full" ]]; then
        #             for pkg in "${!packages[@]}"; do
        #                 for ver in ${packages[$pkg]}; do
        #                     echo "$pkg.*$ver"
        #                     if echo "$content" | grep -q "$pkg.*$ver"; then
        #                         echo "      ⚠️ Vulnerability: $pkg@$ver in $repo@$branch/$path"
        #                     fi
        #                 done
        #             done
        #         else
        #             for pkg in "${!packages[@]}"; do
        #                 if echo "$content" | grep -q -e "$pkg"; then
        #                     echo "      ⚠️ Package match $pkg in $repo@$branch/$path"
        #                 fi
        #             done
        #         fi
        #     done
        # done

  done

  HAS_NEXT=$(echo "$RESPONSE" | jq -r '.data.organization.repositories.pageInfo.hasNextPage')
  CURSOR=$(echo "$RESPONSE" | jq -r '.data.organization.repositories.pageInfo.endCursor')
done

read -p "Press Enter to exit..."