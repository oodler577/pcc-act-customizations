use strict;
use warnings;
use Test::More;
use FindBin;
use Template;
use lib "$FindBin::Bin/../scripts/lib";
use Pcc::Deploy qw(read_text);
my $r="$FindBin::Bin/..";
my $ref=$ENV{ACT_REFERENCE_LIB} || '/opt/pcc-browser/act-reference/lib';
$ref=~s{/lib/?$}{};
my $tt=Template->new({
 INCLUDE_PATH=>["$r/theme/actdocs/templates","$r/editions/conference","$ref/conferences/demo/actdocs/templates","$ref/templates"],
 ENCODING=>'UTF-8',
});
my $vars={global=>{request=>{conference=>'conference',language=>'en',base_url=>'https://conference.perlcommunity.org'},config=>{general_full_uri=>'https://conference.perlcommunity.org/'}},
 make_uri=>sub{"/conference/$_[0]"},make_uri_info=>sub{'/conference/'.join('/',@_)},loc=>sub{$_[0]},date_format=>sub{'Central time'}};
my $html;
$tt->process('speaker-faq.html',$vars,\$html) or die $tt->error;
like($html,qr{<link rel="canonical" href="https://conference.perlcommunity.org/conference/speaker-faq.html">},'canonical FAQ');
is(()=$html=~/<h3 id=/g,28,'all FAQ questions');
like($html,qr/All times we mention are US Central Time \(Austin, Texas\), unless otherwise noted/, 'all mentioned times default to Central');
my %ids=map {$_=>1} $html=~/\bid="([^"]+)"/g;
for my $id ($html=~/href="#([^"]+)"/g){ok($ids{$id},"anchor $id resolves")}
unlike($html,qr{mailto:|zoom\.us/|meet\.google\.com/|brett\.estrade\@},'FAQ exposes no private links or addresses');
like($html,qr{href="/newtalk"},'current submission entry point');
for my $id(qw(winter2026 summer2027)){
 my $ctx={%$vars,global=>{request=>{conference=>$id,language=>'en',base_url=>'https://conference.perlcommunity.org'},config=>{}},
 make_uri=>sub{"/$id/$_[0]"},make_uri_info=>sub{"/$id/".join('/',@_)},talk_id=>42,title=>'Example talk',user=>{first_name=>'Test',last_name=>'Speaker'},talk=>{title=>'Example talk',duration=>30,talk_id=>42}};
 my $receipt='';
 $tt->process('talk/added',$ctx,\$receipt) or die $tt->error;
 like($receipt,qr{href="/conference/speaker-faq.html#acceptance-and-scheduling"},'receipt explains next steps');
 like($receipt,qr{href="/$id/main"},'receipt links to edition account');
 my $mail='';
 $tt->process('talk/notify_accept_body',$ctx,\$mail) or die $tt->error;
 like($mail,qr{https://conference.perlcommunity.org/conference/speaker-faq.html},'acceptance email includes FAQ');
 like($mail,qr{Not scheduled yet},'acceptance preserves unscheduled status');
 like($mail,qr{reply to acknowledge},'acknowledgment remains separate');
 unlike($mail,qr{<a |zoom\.us/},'plain text email contains no private meeting link');
}
done_testing;
