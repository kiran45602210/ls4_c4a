#!/usr/bin/env python3
import sys
import os
import re
import html
import smtplib
from pathlib import Path
from email.mime.multipart import MIMEMultipart
from email.mime.text import MIMEText
from email.mime.base import MIMEBase
from email import encoders
from email.utils import formataddr

# User dictionary mapping trigger names to email addresses
to_user_dict = {
    "ranjith c": "ranjith.c@librewireless.com",
    "radhakrishnan b": "radhakrishnan.b@librewireless.com",
    "mahendra.naik": "mahendra.naik@librewireless.com",
    "sandeep.rathod": "sandeep.rathod@librewireless.com"
}

fromaddr = "librebuildserver@gmail.com"
#toaddr=["kirankumar.c@librewireless.com"]
toaddr = [
    'sathishkumar.ramaraj@librewireless.com', 
    'shiv.l@librewireless.com',
    'prem.chandher@librewireless.com', 
    'anoop@librewireless.com',
    "ranjith.c@librewireless.com",
    'ramya.reddy@librewireless.com',
    'kannan.s@librewireless.com',
    'arunkumar.a@librewireless.com',
    'radhakrishnan.b@librewireless.com',
    'vinaykumar.g@librewireless.com',
    'sampath.s@librewireless.com'
    
]
#cc=["kirankumar.c@librewireless.com"]
cc = [
    'kirankumar.c@librewireless.com',
    'itsupport@librewireless.com',
    'manimaran.murugesan@librewireless.com',
    'sandeep.rathod@librewireless.com',
    'mahendra.naik@librewireless.com'
]

# Extract command-line positional arguments
variable           = sys.argv[1]   # Platform / Project ID (e.g. LS4_Build)
status             = sys.argv[2]   # Status ("Successful" or "Failed")
logfile_path       = sys.argv[3]   # Path to zip/log file
data               = sys.argv[4]   # Text body / details
revision           = sys.argv[5]   # SVN Revision
build_version      = sys.argv[6]   # Version number
build_triggered_by = sys.argv[7]   # Trigger user
machine            = sys.argv[8]   # Target Machine (e.g., rtl8730elh-va7)
distro             = sys.argv[9]   # Target Distro (e.g., libre-generic)
build_target       = sys.argv[10]  # Target command (e.g., m, mbist)
normal_dtb         = sys.argv[11]  # Normal DTB file
recovery_dtb       = sys.argv[12]  # Recovery DTB file
build_link         = sys.argv[13] if len(sys.argv) > 13 else "N/A"

# Append trigger user to recipients if matched
matched_values = [value for key, value in to_user_dict.items() if build_triggered_by.lower() in key]
if matched_values:
    toaddr.append(matched_values[0])

def delete_zip_files():
    directory = str(Path(__file__).absolute().parent.parent) + os.sep + "automation_script" + os.sep
    if os.path.exists(directory):
        for filename in os.listdir(directory):
            if filename.endswith(".zip"):
                file_path = os.path.join(directory, filename)
                try:
                    os.remove(file_path)
                except Exception:
                    pass

def handle_file(filename):
    zip_path = str(Path(__file__).absolute().parent.parent) + os.sep + "automation_script" + os.sep
    src_path = zip_path + filename

    if os.path.exists(src_path):
        if Path(src_path).name == "upload_patch.zip":
            dest_path = os.path.join(zip_path, "applied_patchs.zip")
            os.rename(src_path, dest_path)
            return dest_path
        if Path(src_path).name == "manual_change.zip":
            dest_path = os.path.join(zip_path, "applied_manual_changes.zip")
            os.rename(src_path, dest_path)
            return dest_path
    return None

def _is_failed():
    return status.lower() == "failed"

def _build_subject():
    if _is_failed():
        return f"LS4 Build Failed | {variable} | Revision #{str(revision).strip()} | Triggered by {build_triggered_by}"
    return f"LS4 Build Successful | Version {build_version} | {variable} | Triggered by {build_triggered_by}"

def _linkify(text):
    return re.sub(
        r"(https?://[^\s<]+)",
        r'<a href="\1" style="color:#1a56db;text-decoration:none;">\1</a>',
        text,
    )

def _format_details_html(raw_data):
    escaped = html.escape((raw_data or "").strip())
    escaped = re.sub(r"\*\*\s*(.*?)\s*\*\*", r"<strong>\1</strong>", escaped)
    escaped = escaped.replace("\n", "<br>\n")
    return _linkify(escaped)

def _compose_plain_body():
    if _is_failed():
        greeting = (
            "Hello Team,\n\n"
            "The LS4 image build has failed. Please review the build parameters, "
            "details below, and the attached logs.\n"
        )
        closing = (
            "Please investigate the failure and share an update once resolved.\n\n"
            "Regards,\n"
            "Libre Build Team"
        )
    else:
        greeting = (
            "Hello Team,\n\n"
            "The LS4 image build has completed successfully. Please find the detailed "
            "build specifications and artifact locations below.\n"
        )
        closing = (
            "Kindly back up the generated build artifacts.\n\n"
            "Regards,\n"
            "Libre Build Team"
        )

    summary = (
        "------------------------------------------------------------\n"
        "LS4 Build Configuration Details\n"
        "------------------------------------------------------------\n"
        f"MACHINE         : {machine}\n"
        f"DISTRO          : {distro}\n"
        f"BUILD TARGET    : {build_target}\n"
        f"VERSION NUMBER  : {build_version}\n"
        f"NORMAL DTB      : {normal_dtb}\n"
        f"RECOVERY DTB    : {recovery_dtb}\n"
        f"BUILD LINK      : {build_link}\n"
        f"SVN REVISION    : {str(revision).strip()}\n"
        f"STATUS          : {status}\n"
        f"TRIGGERED BY    : {build_triggered_by}\n"
        "------------------------------------------------------------\n\n"
        "Build Details & Artifact Path\n"
        "------------------------------------------------------------\n"
        f"{(data or '').strip()}\n"
        "------------------------------------------------------------\n"
    )
    return f"{greeting}\n{summary}\n\n{closing}"

def _compose_html_body():
    failed = _is_failed()
    banner_bg = "#b91c1c" if failed else "#15803d"
    banner_text = "LS4 BUILD FAILED" if failed else "LS4 BUILD SUCCESSFUL"
    intro = (
        "The LS4 image build has failed. Please review the build parameters and logs."
        if failed
        else "The LS4 image build has completed successfully. Please find the details below."
    )
    footer_note = (
        "Please investigate the failure and share an update once available."
        if failed
        else "HI \nIT Team,\nKindly verify and back up the generated build artifacts."
    )
    details_html = _format_details_html(data)

    return f"""\
<html>
  <body style="margin:0;padding:0;background:#f3f4f6;font-family:Arial,Helvetica,sans-serif;color:#111827;">
    <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="background:#f3f4f6;padding:24px 0;">
      <tr>
        <td align="center">
          <table role="presentation" width="680" cellspacing="0" cellpadding="0" style="background:#ffffff;border:1px solid #e5e7eb;border-radius:8px;overflow:hidden;">
            <tr>
              <td style="background:{banner_bg};color:#ffffff;padding:16px 24px;font-size:18px;font-weight:bold;letter-spacing:0.4px;">
                {banner_text}
              </td>
            </tr>
            <tr>
              <td style="padding:24px;">
                <p style="margin:0 0 16px 0;font-size:14px;line-height:1.5;">Hello Team,</p>
                <p style="margin:0 0 20px 0;font-size:14px;line-height:1.5;">{html.escape(intro)}</p>
                
                <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="border-collapse:collapse;margin:0 0 20px 0;">
                  <tr>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;color:#6b7280;width:160px;">MACHINE</td>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;font-weight:bold;">{html.escape(str(machine))}</td>
                  </tr>
                  <tr>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;color:#6b7280;">DISTRO</td>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;">{html.escape(str(distro))}</td>
                  </tr>
                  <tr>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;color:#6b7280;">BUILD TARGET</td>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;">{html.escape(str(build_target))}</td>
                  </tr>
                  <tr>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;color:#6b7280;">VERSION NUMBER</td>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;font-weight:bold;">{html.escape(str(build_version))}</td>
                  </tr>
                  <tr>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;color:#6b7280;">NORMAL DTB</td>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;">{html.escape(str(normal_dtb))}</td>
                  </tr>
                  <tr>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;color:#6b7280;">RECOVERY DTB</td>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;">{html.escape(str(recovery_dtb))}</td>
                  </tr>
                  <tr>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;color:#6b7280;">BUILD LINK</td>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;">{_linkify(html.escape(str(build_link)))}</td>
                  </tr>
                  <tr>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;color:#6b7280;">SVN REVISION</td>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;">{html.escape(str(revision).strip())}</td>
                  </tr>
                  <tr>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;color:#6b7280;">STATUS</td>
                    <td style="padding:8px 0;border-bottom:1px solid #e5e7eb;font-size:13px;font-weight:bold;color:{banner_bg};">{html.escape(str(status))}</td>
                  </tr>
                  <tr>
                    <td style="padding:8px 0;font-size:13px;color:#6b7280;">TRIGGERED BY</td>
                    <td style="padding:8px 0;font-size:13px;">{html.escape(str(build_triggered_by))}</td>
                  </tr>
                </table>

                <p style="margin:20px 0 0 0;font-size:14px;line-height:1.5;">{html.escape(footer_note)}</p>
                <p style="margin:20px 0 0 0;font-size:14px;line-height:1.5;">
                  Regards,<br>
                  <strong>Libre Build Team</strong>
                </p>
              </td>
            </tr>
          </table>
        </td>
      </tr>
    </table>
  </body>
</html>
"""

def sendmail():
    msg = MIMEMultipart("mixed")
    msg['From'] = formataddr(("Libre Build Server", fromaddr))
    msg['To'] = ", ".join(toaddr)
    msg['Cc'] = ", ".join(cc)
    all_recipients = toaddr + cc
    
    alternative = MIMEMultipart("alternative")
    alternative.attach(MIMEText(_compose_plain_body(), "plain", "utf-8"))
    alternative.attach(MIMEText(_compose_html_body(), "html", "utf-8"))
    msg.attach(alternative)

    if _is_failed():
        filename = logfile_path.split("/")[-1] if logfile_path else "build_failure.log"
        msg['X-Priority'] = '2'
    else:
        filename = f"{build_version}_Logs.zip"
        
    msg['Subject'] = _build_subject()

    if logfile_path and os.path.exists(logfile_path):
        with open(logfile_path, "rb") as attachment:
            part = MIMEBase('application', 'octet-stream')
            part.set_payload(attachment.read())
            encoders.encode_base64(part)
            part.add_header('Content-Disposition', f"attachment; filename= {filename}")
            msg.attach(part)

    files_to_attach = ["manual_change.zip", "upload_patch.zip"]
    for file_to_attach in files_to_attach:
        renamed_file = handle_file(file_to_attach)
        if renamed_file and os.path.exists(renamed_file):
            with open(renamed_file, "rb") as attachment:
                part = MIMEBase('application', 'octet-stream')
                part.set_payload(attachment.read())
                encoders.encode_base64(part)
                part.add_header('Content-Disposition', f"attachment; filename= {Path(renamed_file).name}")
                msg.attach(part)
                
    server = smtplib.SMTP('smtp.gmail.com', 587)
    server.starttls()
    server.login(fromaddr, "auwvzwimnxrjrbuo")
    text = msg.as_string()
    server.sendmail(fromaddr, all_recipients, text)
    server.quit()

try:
    print("[INFO] Sending LS4 build status email...")
    sendmail()
    delete_zip_files()
    print("[INFO] Build status email sent successfully.")
except Exception as e:
    print(f"[ERROR] Failed to send email: {e}")
    sys.exit(1)
