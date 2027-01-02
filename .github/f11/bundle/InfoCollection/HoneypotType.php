<?php

declare(strict_types=1);

namespace Netgen\Bundle\SiteBundle\InfoCollection;

use EzSystems\EzPlatformContentForms\Form\Type\FieldType\TextLineFieldType;
use Symfony\Component\Form\AbstractType;
use Symfony\Component\Form\FormBuilderInterface;

/**
 * A field that visitors do not see. Programs that fill in every field of a form fill it in, too.
 */
final class HoneypotType extends AbstractType
{
    public function getBlockPrefix(): string
    {
        return 'honeypot';
    }

    public function buildForm(FormBuilderInterface $builder, array $options): void
    {
        $builder->add(
            'value',
            TextLineFieldType::class,
            [
                'label' => $options['label'],
                'translation_domain' => $options['translation_domain'],
            ]
        );
    }
}
