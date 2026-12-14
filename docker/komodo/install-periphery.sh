curl -sSL https://raw.githubusercontent.com/moghtech/komodo/main/scripts/setup-periphery.py \
  | sudo python3 - \
  --core-address="wss://komodo.jjcasa.net:9120" \
  --connect-as="$HOSTNAME" \
  --onboarding-key=""