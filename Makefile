# Calidad de inf05 en local. Las mismas metas corren en GitHub Actions en los PR
# hacia main (.github/workflows/calidad.yml).
#   make calidad        sintaxis + linters (yamllint, ansible-lint, shellcheck) + pruebas unitarias
#   make integracion    rol secretos_servicios contra Infisical (requiere INFISICAL_TOKEN)

ANSIBLE_PLAYBOOK ?= ansible-playbook
PRUEBA_DIR ?= $(shell mktemp -d -u /tmp/inf05-XXXXXX)

.PHONY: calidad dependencias sintaxis lint yamllint ansible-lint shellcheck pruebas integracion

calidad: sintaxis lint pruebas

dependencias:
	ansible-galaxy collection install -r requirements.yml

sintaxis:
	$(ANSIBLE_PLAYBOOK) sitio.yml --syntax-check
	$(ANSIBLE_PLAYBOOK) tests/unitarias.yml --syntax-check
	$(ANSIBLE_PLAYBOOK) tests/integracion_infisical.yml --syntax-check

lint: yamllint ansible-lint shellcheck

yamllint:
	yamllint --strict .

ansible-lint:
	ansible-lint

# Scripts de shell (respaldos y sus dobles de prueba).
shellcheck:
	shellcheck roles/respaldos/files/acciones-ud-respaldo roles/observabilidad/files/acciones-ud-logs-diarios \
		scripts/*.sh tests/respaldos/* tests/logs-diarios/*

pruebas:
	PRUEBA_DIR=$(PRUEBA_DIR) $(ANSIBLE_PLAYBOOK) tests/unitarias.yml
	rm -rf $(PRUEBA_DIR)

integracion:
	@test -n "$$INFISICAL_TOKEN" || test -n "$$INFISICAL_CLIENT_ID" || { echo "Falta INFISICAL_TOKEN o la identidad de máquina"; exit 1; }
	PRUEBA_DIR=$(PRUEBA_DIR) $(ANSIBLE_PLAYBOOK) tests/integracion_infisical.yml
	rm -rf $(PRUEBA_DIR)
