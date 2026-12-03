bash docker_generate_user_keys.sh
IP="$(hostname -I | awk '{print $1}')"
bash docker_start_policy_engine.sh --interface "$IP"
# bash docker_start_guardian.sh /tmp/asset_data.txt
bash docker_start_registries.sh --interface "$IP"
