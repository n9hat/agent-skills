"""config.py: loads the service settings from a YAML file."""
import yaml


def load_settings(path):
    with open(path, encoding="utf-8") as fh:
        return yaml.safe_load(fh)
