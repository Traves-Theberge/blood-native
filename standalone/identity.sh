slug=""
scheme=bloodtour
ios_id=dev.bloodnative.tour.standalone
android_id=dev.bloodnative.tour
if [ -f "${BLOOD_APP:-examples/tour}/plasma.name" ]; then
  slug="$(cat "${BLOOD_APP:-examples/tour}/plasma.name")"
  if [[ ! "$slug" =~ ^[a-z][a-z0-9]{0,39}$ ]]; then
    echo "Invalid plasma.name. Use one lowercase name with optional digits, up to 40 characters." >&2
    exit 2
  fi
  scheme="plasma$slug"
  ios_id="dev.bloodnative.plasma.$slug"
  android_id="$ios_id"
fi
