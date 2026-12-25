#!perl
# vim:ft=perl
use strict;
use warnings;

use Test::More;
use Email::MIME::Encodings;
use MIME::Types;

use_ok("Email::MIME");

my $txt_ext = join '|', MIME::Types->new->type('text/plain')->extensions;

open IN, "t/Mail/mail-2" or die $!;
undef $/;
my $string = <IN>;
my $obj = Email::MIME->new($string);

isa_ok($obj, "Email::MIME");

is($obj->debug_structure,<<EOF);
+ multipart/related; boundary="----=_NextPart_000_0001_01C3D13C.8846CC50"
     + multipart/alternative; boundary="----=_NextPart_001_0002_01C3D13C.884B8740"
          + text/plain; charset="us-ascii"
          + text/html; charset="us-ascii"
     + application/octet-stream; name="image001.gif"
EOF

my @parts = ($obj->parts)[0]->parts;
my $filename = $parts[0]->filename(1);
like($filename, qr/attachment-\d+-0\.(?:$txt_ext)/, "Filename correct");
my $filename2 = $parts[1]->filename(1);
like($filename2, qr/attachment-\d+-1\.html/, "Filename correct");
is($filename,$parts[0]->filename(1), "Filename consistent");
my $image = ($obj->parts)[1];
is( $image->filename, "image001.gif", "got the image chunk" );
unlike( $image->body_raw, qr{NextPart}, "and not the epilogue" );

# Invent a filename for one part, free it, and then look at the filename of
# each of a series of new parts.  Some of them will be allocated where the
# first one was.  (CVE-2026-120607)
sub filename_survives_address_reuse {
  my ($message, $want, $desc) = @_;

  my @got;
  for (1 .. 500) {
    { my $freed = Email::MIME->new("Content-Type: text/plain\n\nx\n");
      $freed->filename(1); }

    push @got, Email::MIME->new($message)->filename;
  }

  is_deeply(\@got, [ ($want) x 500 ], $desc);
}

filename_survives_address_reuse(
  qq{Content-Type: application/octet-stream\n}
  . qq{Content-Disposition: attachment; filename="evil.exe"\n\nMZ\n},
  "evil.exe",
  "a part's own filename wins over one invented for a freed part",
);

{
  my $part = Email::MIME->new("Content-Type: text/plain\n\nx\n");
  my $invented = $part->filename(1);
  is($part->filename(1), $invented, "an invented filename is stable");
}

done_testing;
