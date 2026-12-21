# STATUS: Transcribed (from the Proxmox lab report, screenshot of the NFS setup on node "pve").
# Commands typed by hand as root on the Proxmox node. The export line is masked in the
# sanitized screenshot; the report text says it shared /mnt/vsan with the whole lab /24 subnet,
# here written as <LAB_SUBNET>. The options below are the ones shown by `exportfs -v`.
apt update
apt install -y nfs-kernel-server
mkdir -p /mnt/vsan
chown nobody:nogroup /mnt/vsan
chmod 777 /mnt/vsan
echo "/mnt/vsan <LAB_SUBNET>(rw,sync,no_subtree_check,no_root_squash)" >> /etc/exports
exportfs -ra
systemctl enable --now nfs-kernel-server
exportfs -v
# exportfs -v output in the lab:
# /mnt/vsan  <LAB_SUBNET>(sync,wdelay,hide,no_subtree_check,sec=sys,rw,secure,no_root_squash,no_all_squash)
