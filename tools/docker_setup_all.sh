bash docker_generate_user_keys.sh
bash docker_start_policy_engine.sh --interface "$(hostname -I | awk '{print $1}')"
# bash docker_start_guardian.sh
bash docker_start_registries.sh
