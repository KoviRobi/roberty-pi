{ config, pkgs, ... }:
{
  environment.systemPackages = [
    pkgs.iw
    pkgs.tcpdump
  ];
  networking.firewall.allowedTCPPorts = [
    8001
    8002
    8003
    8004
  ];
  services = {
    create_ap = {
      enable = true;
      settings = {
        WIFI_IFACE = "wlan0";
        SSID = "roberty-pi";
        PASSPHRASE = "(SmHr6p1V<wi";
        SHARE_METHOD = "none";
        DHCP_HOSTS = builtins.concatStringsSep " " [
          "8c:ce:4e:57:52:4d,192.168.12.209"
          "8c:ce:4e:57:5e:34,192.168.12.226"
          "8c:ce:4e:57:5e:4c,192.168.12.250"
          "cc:8d:a2:50:d3:64,192.168.12.3"
        ];
      };
    };
    caddy.virtualHosts = {
      "http://${config.networking.fqdn}".extraConfig = ''
        redir /power/ivan.durev http://${config.networking.fqdn}:8001
        redir /power/daniel.coffey http://${config.networking.fqdn}:8002
        redir /power/daniel.berhe http://${config.networking.fqdn}:8003
        redir /power/robert.kovacsics http://${config.networking.fqdn}:8004
      '';
      # Ivan Durev
      "http://${config.networking.fqdn}:8001" = {
        extraConfig = ''
          reverse_proxy http://192.168.12.226:80
        '';
      };
      # Daniel Coffey
      "http://${config.networking.fqdn}:8002" = {
        extraConfig = ''
          reverse_proxy http://192.168.12.3:80
        '';
      };
      # Daniel Berhe
      "http://${config.networking.fqdn}:8003" = {
        extraConfig = ''
          reverse_proxy http://192.168.12.209:80
        '';
      };
      # Robert Kovacsics
      "http://${config.networking.fqdn}:8004" = {
        extraConfig = ''
          reverse_proxy http://192.168.12.250:80
        '';
      };
    };
  };
}
