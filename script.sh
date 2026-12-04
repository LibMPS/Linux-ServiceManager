#!/bin/bash

set -e

GREEN="\e[32m"
BOLD_GREEN="\e[1;32m"
YELLOW="\e[33m"
BLUE="\e[34m"
CYAN="\e[36m"
MAGENTA="\e[35m"
WHITE="\e[37m"
GRAY="\e[90m"
RED="\e[31m"
RESET="\e[0m"

service_tag="# Managed-By: LibMPS Linux Service Manager"

tag="${GREEN}|${RESET}"
service_dir="/etc/systemd/system"

header() { printf "%b" "${GREEN}>${RESET} ${WHITE}Service Manager${RESET} ${GRAY}by LibMPS${RESET}\n\n"; }

read_input() {
    local prompt="$1"
    local variable="$2"
    local pattern="${3:-}"
    local error="${4:-}"

    local value

    while true; do
        read -e -r -p $'\001\e[32m|\e[0m\002 '"${prompt}: " value

        if [[ -z "$value" ]]; then
            printf "${RED}|${RESET} Error: %s cannot be empty.\n" "$prompt"
            continue
        fi

        if [[ -n "$pattern" && ! "$value" =~ $pattern ]]; then
            printf "${RED}|${RESET} Error: %s\n" "$error"
            continue
        fi

        printf -v "$variable" '%s' "$value"
        return 0
    done
}

# service utils

generate_service_file() { printf '%s\n' "$service_tag" "" "[Unit]" "Description=$2" "After=network.target" "" "[Service]" "Type=simple" "WorkingDirectory=$3" "ExecStart=$4" "Restart=on-failure" "RestartSec=5" "" "[Install]" "WantedBy=multi-user.target" > "$1"; }

check_service_name_exist() {
    local service_name="$1"

    if [[ -f "/etc/systemd/system/${service_name}.service" ]] || systemctl list-unit-files "${service_name}.service" --no-legend | grep -q .; then
        return 0
    fi

    return 1
}

create_service() {
    local lock_file="/run/lock/service-manager.lock"
    local service_file="/etc/systemd/system/${SERVICE_NAME}.service"
    local temp_file

    exec 200>"$lock_file"

    if ! flock -n 200; then
        printf "${RED}|${RESET} Another service operation is running.\n"
        return 1
    fi

    if check_service_name_exist "$SERVICE_NAME"; then
        printf "${RED}|${RESET} Error: Service already exists!\n"
        return 1
    fi

    temp_file=$(mktemp "/etc/systemd/system/.${SERVICE_NAME}.XXXXXX") || {
        printf "${RED}|${RESET} Error: Failed to create temporary file.\n"
        return 1
    }

    if ! generate_service_file "$temp_file" "$DESCRIPTION" "$WORKING_DIRECTORY" "$EXEC_START"; then
        rm -f "$temp_file"
        return 1
    fi

    chmod 644 "$temp_file"

    if ! ln "$temp_file" "$service_file"; then
        rm -f "$temp_file"
        printf "${RED}|${RESET} Error: Service already exists or cannot be created.\n"
        return 1
    fi

    rm -f "$temp_file"

    if ! systemctl daemon-reload; then
        printf "${RED}|${RESET} Warning: systemctl daemon-reload failed.\n"
        return 1
    fi

    printf "${GREEN}|${RESET} Service created successfully!\n"

    return 0
}

# menu

show_service_View_logs(){
    trap 'stty echo; show_service $1' INT

    clear

    header

    printf "${tag} ${CYAN}Live Logs: $1 (Ctrl+C for Back to Service) ${RESET}\n\n"

    stty -echo
    
    journalctl -u "$1" -f -n 50 --no-pager

    stty echo

    trap - INT
}

show_service_View_Status(){
    local active sub enabled

    trap 'stty echo; show_service $1' INT

    clear

    header

    printf "${tag} View Status: $1\n\n"

    active=$(systemctl show "$1" -p ActiveState --value 2>/dev/null) || active="unknown"
    sub=$(systemctl show "$1" -p SubState --value 2>/dev/null) || sub="unknown"
    enabled=$(systemctl is-enabled "$1" 2>/dev/null) || enabled="disabled"

    printf "  Service Status\n"
    printf "  ├─ Status:  %s\n" "$active"
    printf "  ├─ State:   %s\n" "$sub"
    printf "  └─ Startup: %s\n\n" "$enabled"

    stty -echo

    read -e -p "$(echo -e "${WHITE}Press Enter to go back ${RESET}")" _

    stty echo

    show_service $1

    trap - INT
}

show_service_execute(){
    local SERVICE_NAME="$1"
    local CMD="$2"

    trap 'stty echo; show_service $1' INT

    clear

    header

    case "$CMD" in
        start)
            if systemctl is-active --quiet "$SERVICE_NAME"; then
                echo -e "${YELLOW}Service is already running.${RESET}"
                stty -echo

                read -e -p "$(echo -e "${WHITE}Press Enter to go back ${RESET}")" _

                stty echo
            else
                if systemctl start "$SERVICE_NAME"; then
                    echo -e "${GREEN}Service started successfully.${RESET}"
                else
                    echo -e "${RED}Failed to start service.${RESET}"
                    stty -echo

                    read -e -p "$(echo -e "${WHITE}Press Enter to go back ${RESET}")" _

                    stty echo
                fi
            fi
            ;;
        stop)
            if ! systemctl is-active --quiet "$SERVICE_NAME"; then
                echo -e "${YELLOW}Service is already stopped.${RESET}"
                    stty -echo

                    read -e -p "$(echo -e "${WHITE}Press Enter to go back ${RESET}")" _

                    stty echo
            else
                if systemctl stop "$SERVICE_NAME"; then
                    echo -e "${GREEN}Service stopped successfully.${RESET}"
                else
                    echo -e "${RED}Failed to stop service.${RESET}"
                    stty -echo

                    read -e -p "$(echo -e "${WHITE}Press Enter to go back ${RESET}")" _

                    stty echo
                fi
            fi
            ;;
        restart)
            systemctl daemon-reload # add other commend as reload


            if systemctl restart "$SERVICE_NAME"; then
                echo -e "${GREEN}Service restarted successfully.${RESET}"
            else
                echo -e "${RED}Failed to restart service.${RESET}"
                stty -echo

                read -e -p "$(echo -e "${WHITE}Press Enter to go back ${RESET}")" _

                stty echo
            fi
            ;;
        enable)
            if systemctl is-enabled --quiet "$SERVICE_NAME"; then
                echo -e "${YELLOW}Service is already enabled.${RESET}"
                stty -echo

                read -e -p "$(echo -e "${WHITE}Press Enter to go back ${RESET}")" _

                stty echo
            else
                if systemctl enable "$SERVICE_NAME"; then
                    echo -e "${GREEN}Service enabled successfully.${RESET}"
                else
                    echo -e "${RED}Failed to enable service.${RESET}"
                    stty -echo

                    read -e -p "$(echo -e "${WHITE}Press Enter to go back ${RESET}")" _

                    stty echo
                fi
            fi
            ;;

        disable)
            if ! systemctl is-enabled --quiet "$SERVICE_NAME"; then
                echo -e "${YELLOW}Service is already disabled.${RESET}"
                stty -echo

                read -e -p "$(echo -e "${WHITE}Press Enter to go back ${RESET}")" _

                stty echo
            else
                if systemctl disable "$SERVICE_NAME"; then
                    echo -e "${GREEN}Service disabled successfully.${RESET}"
                else
                    echo -e "${RED}Failed to disable service.${RESET}"
                    stty -echo

                    read -e -p "$(echo -e "${WHITE}Press Enter to go back ${RESET}")" _

                    stty echo
                fi
            fi
            ;;
    esac

    show_service $SERVICE_NAME

    trap - INT
}

show_service_delete(){
    trap 'show_service $1' INT

    clear

    header

    printf "${tag} ${CYAN}delete $1 ${RESET}\n\n"
    
    read -e -p "$(echo -e "${WHITE}write ${GRAY}$1${RESET} to confirm (or anything to cancel): ${RESET}")" choice

    case "$choice" in
    "$1")
        if sudo systemctl disable --now "$1.service"; then
            if sudo rm "/etc/systemd/system/$1.service"; then
                sudo systemctl daemon-reload
                sudo systemctl reset-failed

                echo -e "${GREEN}Service deleted successfully.${RESET}"
                show_services
            else
                echo -e "${RED}Failed to delete service file.${RESET}"
            fi
        else
            echo -e "${RED}Failed to disable service.${RESET}"
        fi
        ;;
    *)
        show_service $1
        ;;
    esac

    trap - INT
}

show_service(){
    trap 'show_services;' INT
    clear

    header

    printf "$tag Manage Service: $1 - $GRAY/etc/systemd/system/$1.service$RESET\n"

    local service_isActive

    if systemctl is-active --quiet "$1"; then
        printf "${tag} ${BLUE}[1]${RESET} Stop Service\n"
        service_isActive=true
    else
        printf "${tag} ${BLUE}[1]${RESET} Start Service\n"
        service_isActive=false
    fi

    local service_isEnabled

    if systemctl is-enabled --quiet "$1"; then
        printf "${tag} ${BLUE}[2]${RESET} Disable Service\n"
        service_isEnabled=true
    else
        printf "${tag} ${BLUE}[2]${RESET} Enable Service\n"
        service_isEnabled=false
    fi

    printf "${tag} ${BLUE}[3]${RESET} Restart Service\n"
    printf "${tag} ${BLUE}[4]${RESET} View Status\n"
    printf "${tag} ${BLUE}[5]${RESET} View Logs\n"
    printf "${tag} ${YELLOW}[6]${RESET} Delete\n"
    printf "${tag} ${RED}[0]${RESET} Back to Services\n\n"

    stty echo

    read -e -p "$(echo -e "${WHITE}Select an option [1-6]: ${RESET}")" choice

    case "$choice" in
    1)
        if [[ "$service_isActive" == true ]]; then
            show_service_execute  $1 "stop"
        else
            show_service_execute  $1 "start"
        fi 
        ;;
    2)
        if [[ "$service_isEnabled" == true ]]; then
            show_service_execute  $1 "disable"
        else
            show_service_execute  $1 "enable"
        fi 
        ;;
    3)
        show_service_execute  $1 "restart"
        ;;
    4)
        show_service_View_Status $1
        ;;
    5)
        show_service_View_logs $1
        ;;
    6)
        show_service_delete $1
        ;;
    0)
        show_services
        ;;
    *)
        show_service $1
        ;;
    esac

    trap - INT
}

show_services(){    
    trap - INT

    clear
    
    header
    
    printf "${tag} Manage Services:\n"

    local index=1
    local file service_name
    local services=()

    while IFS= read -r file; do
        service_name=$(basename "$file" .service)
        services+=("$service_name")

        printf "${tag} ${BLUE}[%d]${RESET} ${WHITE}%s${RESET}\n" "$index" "$service_name"

        ((index++))
    done < <(grep -rlF "$service_tag" "$service_dir" --include='*.service' 2>/dev/null)

    local service_count=$((index - 1))

    printf "${tag} ${RED}[%d]${RESET} Back to Lobby\n\n" "$((0))"

    read -e -p "$(echo -e "${WHITE}Select an option [1-$((service_count))]: ${RESET}")" choice

    if (( choice >= 1 && choice <= service_count )); then
        show_service "${services[choice-1]}"
    else
        case "$choice" in
        0)
            show_lobby
            ;;
        *)
            show_services
            ;;
        esac
    fi
}

show_create(){
    trap 'show_lobby;' INT
    clear

    header

    printf "${GRAY}Enter the following information to create a new service (Ctrl+C for Back to Services).${RESET}\n\n"

    stty echo

    while true; do
        read_input "Service Name" SERVICE_NAME "^[a-zA-Z0-9][a-zA-Z0-9_.@-]*$" "Invalid service name."

        if check_service_name_exist "$SERVICE_NAME"; then
            printf "${RED}|${RESET} Error: Service already exists!\n"
            continue
        fi

        break
    done

    read_input "Description" DESCRIPTION

    read_input "WorkingDirectory" WORKING_DIRECTORY

    read_input "ExecStart" EXEC_START

    create_service

    show_service $SERVICE_NAME

    trap - INT
}

show_about(){
    trap 'close;' INT
    clear
    
    header

    printf "${tag} About Service Manager\n\n"

    printf "${WHITE}Website:${RESET} "
    printf "\e]8;;https://libmps.com\e\\LibMPS\e]8;;\e\n\n"

    printf "${WHITE}Source Code:${RESET} "
    printf "\e]8;;https://github.com/LibMPS/Linux-ServiceManager\e\\GitHub Repository\e]8;;\e\\n\n"

    printf "${GRAY}Thank you for using this project!\n"
    printf "If you find it useful, consider giving it a star on GitHub.\n\n${RESET}"

    stty -echo

    read -e -p "$(echo -e "${WHITE}Press Enter to go back ${RESET}")" _
    stty echo
    show_lobby
    trap - INT
}


show_lobby(){
    trap 'close;' INT

    clear

    header

    printf "${tag} ${BLUE}[1]${RESET} Manage Services - ${GRAY}View services created by this project${RESET}\n"
    printf "${tag} ${BLUE}[2]${RESET} Create Service - ${GRAY}Create a new systemd service${RESET}\n"
    printf "${tag} ${BLUE}[3]${RESET} About :)\n"
    printf "${tag} ${RED}[0]${RESET} Exit\n\n"

    read -e -p "$(echo -e "${WHITE}Select an option [1-3]: ${RESET}")" choice

    case "$choice" in
    1)
        show_services
        ;;
    2)
        show_create
        ;;
    3)
        show_about
        ;;
    0)
        close
        ;;
    *)
        show_lobby
        ;;
    esac

    trap - INT
}

close(){
    printf "\e[?1049l\n"; 
    exit 130
}

printf '\e[?1049h'
show_lobby
